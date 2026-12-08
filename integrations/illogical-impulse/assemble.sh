#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
if (( $# > 1 )); then
    printf 'usage: assemble.sh [destination]\n' >&2
    exit 2
fi
output=${1:-"$root/dist/illogical-impulse"}
[[ -n $output && $output != / ]] || {
    printf 'invalid output directory: %s\n' "$output" >&2
    exit 2
}
if [[ $output != /* ]]; then
    output="$PWD/$output"
fi
output_parent=$(dirname -- "$output")
mkdir -p -- "$output_parent"
output="$(cd -- "$output_parent" && pwd)/$(basename -- "$output")"

if [[ -e $output || -L $output ]]; then
    [[ ! -L $output && -d $output && -f $output/compatibility.json && -f $output/SHA256SUMS.json && ! -e $output/.syncshell-install.json ]] || {
        printf 'refusing to replace an unowned or live installed directory: %s\n' "$output" >&2
        exit 1
    }
fi

machine=$(uname -m)
case "$machine" in
    x86_64) goarch=amd64 ;;
    aarch64) goarch=arm64 ;;
    *) printf 'unsupported architecture: %s\n' "$machine" >&2; exit 1 ;;
esac

temporary=$(mktemp -d "$(dirname -- "$output")/.illogical-XXXXXX")
trap 'rm -rf -- "$temporary"' EXIT
stage="$temporary/package"
mkdir -p -- "$stage/hosts" "$stage/assets/mono" "$stage/bin"

cp -a -- "$root/hosts/illogical-impulse" "$stage/hosts/illogical-impulse"
cp -a -- "$root/shared" "$stage/shared"
cp -a -- "$root/webui" "$stage/webui"
cp -- "$root"/assets/status-*.svg "$stage/assets/"
cp -- "$root"/assets/mono/status-*.svg "$stage/assets/mono/"
cp -- "$root/LICENSE" "$stage/LICENSE"
cp -- "$root/integrations/illogical-impulse/compatibility.json" "$stage/compatibility.json"

host="$stage/hosts/illogical-impulse"
while IFS= read -r -d '' directory; do
    rel=${directory#"$host"}
    rel=${rel#/}
    module="Syncshell.Illogical"
    if [[ -n $rel ]]; then
        IFS=/ read -r -a parts <<<"$rel"
        for part in "${parts[@]}"; do
            module+=".${part^}"
        done
    fi
    {
        printf 'module %s\n' "$module"
        while IFS= read -r qml; do
            base=$(basename -- "$qml")
            [[ $base == Registry.qml ]] && continue
            printf '%s 1.0 %s\n' "${base%.qml}" "$base"
        done < <(find "$directory" -maxdepth 1 -type f -name '*.qml' | LC_ALL=C sort)
    } >"$directory/qmldir"
done < <(find "$host" -type d -print0)

{
    printf 'module Syncshell.Shared\n'
    while IFS= read -r qml; do
        base=$(basename -- "$qml")
        printf '%s 1.0 %s\n' "${base%.qml}" "$base"
    done < <(find "$stage/shared" -maxdepth 1 -type f -name '*.qml' | LC_ALL=C sort)
} >"$stage/shared/qmldir"

cat >"$stage/qmldir" <<'EOF'
module qs.syncshell
singleton Registry 1.0 hosts/illogical-impulse/Registry.qml
IllogicalHost 1.0 hosts/illogical-impulse/IllogicalHost.qml
IllogicalBarEntry 1.0 hosts/illogical-impulse/IllogicalBarEntry.qml
EOF

(cd -- "$root/core" && CGO_ENABLED=0 GOOS=linux GOARCH="$goarch" \
    go build -trimpath -o "$stage/bin/syncshell-core" ./cmd/syncshell-core)
(cd -- "$root/tools" && CGO_ENABLED=0 GOOS=linux GOARCH="$goarch" \
    go build -trimpath -o "$stage/bin/syncshell-ii" ./cmd/syncshell-ii)

revision=$(git -C "$root" rev-parse HEAD)
uncommitted=false
[[ -n $(git -C "$root" status --porcelain) ]] && uncommitted=true
go_ver=$(go version)
jq -n \
    --arg revision "$revision" \
    --argjson uncommitted "$uncommitted" \
    --arg architecture "$machine" \
    --arg go "$go_ver" \
    '{revision: $revision, uncommitted: $uncommitted, architecture: $architecture, go: $go}' \
    >"$stage/build.json"

(
    cd -- "$stage"
    # the checksum manifest is excluded from its own inputs
    # shellcheck disable=SC2094
    find . -type f ! -name SHA256SUMS.json -print0 | LC_ALL=C sort -z | xargs -0 sha256sum \
        | jq -R -s 'split("\n") | map(select(length > 0) | split("  ") | {(.[1] | ltrimstr("./")): .[0]}) | add' \
        >SHA256SUMS.json
)

rm -rf -- "$output"
mv -- "$stage" "$output"
printf '%s\n' "$output"
