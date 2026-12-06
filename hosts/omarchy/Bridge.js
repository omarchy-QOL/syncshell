.pragma library

// Workaround for omacom/omarchy#11796: Omarchy gives widgets on a replacement
// bar such as Station a shell whose serviceFor returns null, so the service
// publishes itself here for its own panel. Remove once that lookup works.
// The service and the panel must import this same file: a library is shared
// per file URL, so a copy elsewhere would be a separate instance.
var active = null
var watchers = []

function publish(service) {
    active = service
    watchers.forEach(watcher => watcher(active))
}

// A retired service must not clear a replacement published during hot reload.
function clear(service) {
    if (active === service)
        publish(null)
}

function current() {
    return active
}

// Calls watcher now and on every change; the returned function stops it.
function watch(watcher) {
    watchers.push(watcher)
    watcher(active)
    return () => watchers = watchers.filter(other => other !== watcher)
}
