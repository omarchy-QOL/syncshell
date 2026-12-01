.pragma library

function localFilePath(value) {
    var path = String(value || "");
    if (path.indexOf("file:") !== 0)
        return path;
    var url = new URL(path);
    if (url.protocol !== "file:" || (url.hostname && url.hostname !== "localhost"))
        return "";
    return decodeURIComponent(url.pathname);
}

function resolveFolderPath(value, homePath) {
    var path = String(value || "");
    if (path === "~")
        return homePath;
    if (path.indexOf("~/") === 0)
        return homePath + path.slice(1);
    if (path.charAt(0) === "/" || !homePath)
        return path;
    return homePath + "/" + path;
}

// As Omarchy opens its settings: the editor in a terminal, or the desktop's
// file handler when neither is found. A missing file starts from the template.
function editorCommand(path, template) {
    var script = '[ -e "$1" ] || [ -z "$2" ] || { mkdir -p "${1%/*}" && printf "%s" "$2" > "$1"; }\n'
        + 'terminal=$(command -v xdg-terminal-exec || command -v "${TERMINAL:-}" || command -v foot || command -v kitty || command -v alacritty || command -v ghostty)\n'
        + 'editor=${VISUAL:-${EDITOR:-nvim}}; editor=${editor%% *}\n'
        + 'if [ -n "$terminal" ] && command -v "$editor" >/dev/null; then exec "$terminal" -e "$editor" "$1"; fi\n'
        + 'exec xdg-open "$1"';
    return ["sh", "-c", script, "sh", String(path), String(template || "")];
}
