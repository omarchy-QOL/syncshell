#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
destination=${1:-"$root/dist/noctalia"}
export_root=""
if [[ ${1:-} == --export ]]; then
    export_root=${2:-"$root/dist/noctalia-export"}
    destination="$export_root/syncshell"
elif (( $# > 1 )); then
    printf 'usage: assemble.sh [destination] | --export [directory]\n' >&2
    exit 2
fi
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || {
    printf 'only Linux x86_64 has offline validation for this package\n' >&2
    exit 1
}
if [[ -e $destination || -L $destination ]]; then
    [[ ! -L $destination && -f $destination/.syncshell-noctalia-package ]] || {
        printf 'refusing to replace an unowned package directory\n' >&2
        exit 1
    }
fi
mkdir -p -- "$(dirname -- "$destination")"
staging=$(mktemp -d "$(dirname -- "$destination")/.noctalia-build.XXXXXX")
trap 'rm -rf -- "$staging"' EXIT
mkdir -p -- "$staging/hosts" "$staging/bin" "$staging/assets/mono"
cp -a -- "$root/hosts/noctalia" "$staging/hosts/"
cp -- "$root/integrations/noctalia/plugin.toml" "$staging/"
cp -a -- "$root/integrations/noctalia/translations" "$staging/"
cp -a -- "$root/webui" "$staging/"
cp -- "$root"/assets/status-*.svg "$staging/assets/"
cp -- "$root"/assets/mono/status-*.svg "$staging/assets/mono/"
cp -- "$root/assets/LICENSE.md" "$staging/assets/"
cp -- "$root/LICENSE" "$staging/"
mkdir -p -- "$staging/notices"
cp -- "$root/packaging/bundled/LICENSE.golang" "$staging/notices/"
cp -- "$root/hosts/noctalia/README.md" "$staging/README.md"
(
    cd -- "$root/core"
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -buildvcs=false \
        -ldflags='-s -w' -o "$staging/bin/syncshell-core" ./cmd/syncshell-core
    sys_directory=$(go list -m -f '{{.Dir}}' golang.org/x/sys)
    cp -- "$sys_directory/LICENSE" "$staging/notices/LICENSE.x-sys"
)
printf 'linux/amd64\nnoctalia a5444b9a2c2bc7c1aed5c59298a268e45de14055\nplugin-api 56\n' \
    > "$staging/.syncshell-noctalia-package"

# Verify staged payload shape, entries, translation keys, and Luau require() targets.
staging_real=$(realpath -- "$staging")
[[ -x $staging/bin/syncshell-core ]]
[[ $(head -c 4 "$staging/bin/syncshell-core" | od -An -tx1 | tr -d ' \n') == 7f454c46 ]]
[[ -f $staging/plugin.toml && -f $staging/LICENSE && -f $staging/webui/gui/syncshell-modern/index.html ]]
[[ -z $(find "$staging" -type l -print -quit) ]]
[[ -z $(find "$staging" \( -name '*.qml' -o -name '*.go' -o -name '*.cpp' -o -name TODO -o -name tests -o -name .git \) -print -quit) ]]

declare -A entry_counts=([service]=0 [widget]=0 [panel]=0)
declare -A entry_paths=()
label_keys=()
section=""
while IFS= read -r line; do
    trimmed=${line#"${line%%[![:space:]]*}"}
    if [[ $trimmed =~ ^\[\[([a-z]+)\]\]$ ]]; then
        section=${BASH_REMATCH[1]}
        if [[ -n ${entry_counts[$section]+x} ]]; then
            entry_counts[$section]=$(( entry_counts[$section] + 1 ))
        fi
        continue
    elif [[ $trimmed == '['* ]]; then
        section=""
        continue
    fi
    if [[ -n $section && -n ${entry_counts[$section]+x} && $trimmed =~ ^entry[[:space:]]*=[[:space:]]*\"([^\"[:cntrl:]]+)\" ]]; then
        entry_rel=${BASH_REMATCH[1]}
        entry_full=$(realpath -m -- "$staging_real/$entry_rel")
        [[ $entry_rel == *.luau && $entry_full == "$staging_real"/* && -f $entry_full ]] || {
            printf 'invalid %s entry: %s\n' "$section" "$entry_rel" >&2
            exit 1
        }
        entry_paths["$entry_full"]=1
    fi
    rest=$line
    while [[ $rest =~ label_key[[:space:]]*=[[:space:]]*\"([^\"]+)\"(.*)$ ]]; do
        label_keys+=("${BASH_REMATCH[1]}")
        rest=${BASH_REMATCH[2]}
    done
done < "$staging/plugin.toml"

for kind in service widget panel; do
    (( entry_counts[$kind] == 1 )) || {
        printf 'expected exactly 1 [[%s]] entry, got %d\n' "$kind" "${entry_counts[$kind]}" >&2
        exit 1
    }
done
(( ${#entry_paths[@]} == 3 )) || {
    printf 'expected 3 distinct entrypoints in plugin.toml, got %d\n' "${#entry_paths[@]}" >&2
    exit 1
}
(( ${#label_keys[@]} > 0 )) || {
    printf 'no label_key entries found in plugin.toml\n' >&2
    exit 1
}
printf '%s\n' "${label_keys[@]}" \
    | jq -R -s --slurpfile tr "$staging/translations/en.json" -e '
        split("\n") | map(select(length > 0)) | all(. as $k | $tr[0] | has($k))
    ' >/dev/null || {
        printf 'missing translation key referenced by plugin.toml\n' >&2
        exit 1
    }

while IFS= read -r -d '' luau_file; do
    luau_real=$(realpath -- "$luau_file")
    base_dir=$(dirname -- "$luau_real")
    [[ -n ${entry_paths[$luau_real]+x} ]] && base_dir=$staging_real
    while IFS= read -r line; do
        rest=$line
        while [[ $rest =~ require\(\"([^\"]+)\"\)(.*)$ ]]; do
            req=${BASH_REMATCH[1]}
            rest=${BASH_REMATCH[2]}
            resolved=$(realpath -m -- "$base_dir/$req")
            [[ $resolved == "$staging_real"/* && -f $resolved ]] || {
                printf 'unresolved Luau require("%s") in %s\n' "$req" "$luau_file" >&2
                exit 1
            }
        done
    done < "$luau_file"
done < <(find "$staging/hosts/noctalia" -type f -name '*.luau' -print0)

(
    cd -- "$staging"
    # the checksum manifest is excluded from its own inputs
    # shellcheck disable=SC2094
    find . -type f ! -name PACKAGE-SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > PACKAGE-SHA256SUMS
)
catalog_tmp=""
if [[ -n $export_root ]]; then
    declare -A manifest_kv=()
    while IFS= read -r line; do
        trimmed=${line#"${line%%[![:space:]]*}"}
        [[ $trimmed == '['* ]] && break
        [[ -z $trimmed || $trimmed == '#'* ]] && continue
        [[ $trimmed != *=* ]] && continue
        key=${trimmed%%=*}
        val=${trimmed#*=}
        key=${key//[[:space:]]/}
        val=${val#"${val%%[![:space:]]*}"}
        val=${val%"${val##*[![:space:]]}"}
        if [[ $val == *'"""'* || $val == *"'''"* || ( $val == '['* && $val != *']'* ) ]]; then
            printf 'unsupported multi-line catalog value for %s in plugin.toml\n' "$key" >&2
            exit 1
        fi
        manifest_kv["$key"]=$val
    done < "$staging/plugin.toml"
    catalog_tmp="$staging.catalog.toml"
    trap 'rm -rf -- "$staging" "$catalog_tmp"' EXIT
    {
        printf '[[plugin]]\n'
        for key in id name version author license icon description plugin_api tags dependencies; do
            [[ -n ${manifest_kv[$key]+x} ]] || { printf 'missing catalog key: %s\n' "$key" >&2; exit 1; }
            printf '%s = %s\n' "$key" "${manifest_kv[$key]}"
        done
    } > "$catalog_tmp"
fi
if [[ -d $destination ]]; then rm -rf -- "$destination"; fi
mv -- "$staging" "$destination"
if [[ -n $catalog_tmp ]]; then
    mv -- "$catalog_tmp" "$export_root/catalog.toml"
fi
printf '%s\n' "$destination"
