.pragma library

function clone(value) {
    return JSON.parse(JSON.stringify(value));
}

function byId(rows, id) {
    return (rows || []).find(function (row) { return row.id === id; }) || null;
}

function basename(path) {
    return String(path || "").replace(/\/+$/, "").split("/").pop() || "/";
}

// Omarchy's groups: a paused folder counts as paused whatever its last state.
function folderGroup(folder, fresh) {
    if (!fresh) return "unknown";
    if (folder.paused) return "paused";
    var status = folder.status || {};
    if (status.error || status.pullErrors > 0 || (status.errors || []).length
            || status.state === "error") return "errors";
    if (String(status.state).indexOf("scan") === 0 || status.state === "syncing"
            || status.needTotalItems > 0) return "active";
    return status.state === "idle" ? "ready" : "unknown";
}

function folderOptions(folders, fresh, groups, sort, query) {
    var rows = (folders || []).map(function (folder) {
        var label = basename(folder.path) || folder.label || folder.id;
        var duplicate = folders.some(function (other) {
            return other.id !== folder.id && basename(other.path) === label;
        });
        return {
            id: folder.id,
            label: label + (duplicate ? " (" + folder.path + ")" : ""),
            description: [folder.label, folder.path, folder.id].filter(Boolean).join(" · "),
            group: folderGroup(folder, fresh),
            status: folderDisplay(folder, fresh, false).label,
            role: folderDisplay(folder, fresh, false).role,
            help: folderDisplay(folder, fresh, false).help
        };
    });
    rows = rows.filter(function (row) {
        return (!groups || groups.indexOf(row.group) >= 0) && matches(row, query);
    });
    return rows.sort(function (a, b) {
        var priority = (a.group === sort ? 0 : 1) - (b.group === sort ? 0 : 1);
        if ((sort === "active" || sort === "errors") && priority) return priority;
        var left = a.label.toLowerCase(), right = b.label.toLowerCase();
        return left < right ? -1 : left > right ? 1 : a.id.localeCompare(b.id);
    });
}

function matches(row, query) {
    var haystack = [row.label, row.description, row.id].join(" ").toLowerCase();
    return String(query || "").toLowerCase().trim().split(/\s+/).every(function (word) {
        return haystack.indexOf(word) >= 0;
    });
}

function toggle(ids, id) {
    return ids.indexOf(id) < 0 ? ids.concat([id]) : ids.filter(function (value) { return value !== id; });
}

function allState(ids, available) {
    var count = available.filter(function (id) { return ids.indexOf(id) >= 0; }).length;
    return count === 0 ? "none" : count === available.length ? "all" : "mixed";
}

function toggleAll(ids, visible) {
    if (allState(ids, visible) === "all")
        return ids.filter(function (id) { return visible.indexOf(id) < 0; });
    return ids.concat(visible.filter(function (id) { return ids.indexOf(id) < 0; }));
}

function bytes(value) {
    var size = Math.max(0, Number(value || 0)), unit = 0;
    var units = ["B", "KiB", "MiB", "GiB", "TiB"];
    while (size >= 1024 && unit < units.length - 1) { size /= 1024; unit++; }
    return (unit ? size.toFixed(size >= 10 ? 0 : 1) : String(Math.round(size))) + " " + units[unit];
}

// Each pane is bounded separately; opening a form never moves the main pane.
// `gap` keeps the panes off the bar; the side card itself touches the main pane:
// `overlap` is the transparent room both windows keep around their cards.
function geometry(screenWidth, screenHeight, anchor, mainSize, sideSize, edge, gap, padding, overlap) {
    overlap = overlap || 0;
    var left = edge === "left" ? anchor.x + anchor.width + gap : padding;
    var right = edge === "right" ? anchor.x - gap : screenWidth - padding;
    var top = edge === "top" ? anchor.y + anchor.height + gap : padding;
    var bottom = edge === "bottom" ? anchor.y - gap : screenHeight - padding;
    left = Math.max(padding, Math.min(left, screenWidth - padding - 1));
    right = Math.max(left + 1, Math.min(right, screenWidth - padding));
    top = Math.max(padding, Math.min(top, screenHeight - padding - 1));
    bottom = Math.max(top + 1, Math.min(bottom, screenHeight - padding));
    var width = Math.min(mainSize.width, right - left);
    var height = Math.min(mainSize.height, bottom - top);
    var x = edge === "left" ? left : edge === "right" ? right - width : anchor.x + anchor.width - width;
    var y = edge === "bottom" ? bottom - height : edge === "top" ? top : anchor.y;
    x = Math.max(left, Math.min(x, right - width));
    y = Math.max(top, Math.min(y, bottom - height));
    var sideWidth = Math.min(sideSize.width, right - left);
    var sideHeight = Math.min(sideSize.height, bottom - top);
    var sideX = x + width - overlap;
    var sideY = Math.max(top, Math.min(y + (sideSize.offset || 0), bottom - sideHeight));
    var stacked = false;
    if (sideX + sideWidth > right) {
        sideX = x - sideWidth + overlap;
        if (sideX < left) {
            stacked = sideSize.visible !== false;
            sideX = Math.max(left, Math.min(x, right - sideWidth));
            if (stacked) {
                sideHeight = Math.min(sideHeight, Math.max(1, (bottom - top + overlap) * 0.5));
                height = Math.min(height, Math.max(1, bottom - top - sideHeight + overlap));
                y = edge === "bottom" ? bottom - height : top;
                sideY = edge === "bottom" ? y - sideHeight + overlap : y + height - overlap;
            }
        }
    }
    return {main: {x: x, y: y, width: width, height: height},
        side: {x: sideX, y: sideY, width: sideWidth, height: sideHeight}, stacked: stacked};
}

function deviceFolderOptions(folders, device, fresh, unconfirmed) {
    if (!device) return [];
    return folders.filter(folder => (folder.devices || []).some(member => member.id === device.id))
        .map(function (folder) {
            var member = folder.devices.find(member => member.id === device.id);
            var state = fresh && device.connected && !device.paused ? member.remoteState : "unknown";
            var confirmed = state === "valid" || state === "paused";
            return {id: folder.id, label: folder.label || basename(folder.path) || folder.id,
                confirmed: confirmed, description: folder.id + " · " + (state === "notSharing"
                    ? "Remote is not sharing back" : !confirmed ? "Remote acceptance unconfirmed"
                    : state === "paused" ? "Remote folder paused" : "Shared")};
        }).filter(row => row.confirmed !== unconfirmed);
}

function folderDisplay(folder, fresh, rescanning) {
    var status = folder.status || {};
    var errors = !!status.error || Number(status.pullErrors || 0) > 0
        || (status.errors || []).length > 0 || status.state === "error";
    var scanning = rescanning || String(status.state || "").indexOf("scan") === 0;
    var syncing = status.state === "syncing" || Number(status.needTotalItems || 0) > 0;
    var unknown = !fresh || !status.state || status.state === "unknown";
    var label = unknown ? "Unknown"
        : folder.paused ? "Paused" : errors ? "Errors"
        : scanning && syncing ? "Scanning and syncing" : scanning ? "Scanning"
        : syncing ? "Syncing" : "Up to date";
    return {label: label, hasErrors: errors, scanning: scanning, syncing: syncing,
        role: unknown ? "muted" : folder.paused ? "warning" : errors ? "danger"
            : scanning ? "warning" : syncing ? "accent" : "success",
        help: unknown ? (!fresh ? "Current status unavailable; values are last reported" : "Folder status not yet available")
            : folder.paused ? "Synchronization is paused; files are kept"
            : errors ? "Open diagnostics for affected paths and error reasons"
            : scanning ? "Reading local changes; completion waits for the scan to settle"
            : syncing ? "Changes remain to be synchronized" : "No pending changes reported"};
}

function diagnostics(folders, fresh) {
    return (folders || []).filter(folder => folderDisplay(folder, fresh, false).hasErrors)
        .map(function (folder) {
            var status = folder.status || {}, errors = status.errors || [];
            return {id: folder.id, label: folder.label || basename(folder.path) || folder.id,
                path: folder.path || "", reason: String(status.error || ""),
                errors: errors, shown: errors.length,
                total: Math.max(errors.length, Number(status.pullErrors || 0)), fresh: fresh};
        });
}

function totals(folders) {
    return (folders || []).reduce(function (sum, folder) {
        sum.files += Number((folder.status || {}).globalFiles || 0);
        sum.bytes += Number((folder.status || {}).globalBytes || 0);
        return sum;
    }, {files: 0, bytes: 0});
}

function iconVariant(state) {
    var phase = state.phase || "", lifecycle = state.lifecycle || {};
    if (phase.indexOf("core-") === 0 || phase === "error") return "notify";
    if (!state.online) return lifecycle.canControl && lifecycle.active === false ? "pause" : "notify";
    if (state.folderProblemCount > 0) return "notify";
    if (state.syncingFolderCount > 0 || state.busy) return "sync";
    return "default";
}

function offerKey(offer) {
    return JSON.stringify([String(offer.folderId), String(offer.deviceId)]);
}

function offerOptions(offers, deviceName) {
    return (offers || []).map(offer => ({id: offerKey(offer),
        label: offer.label || offer.folderId,
        description: offer.folderId + " · " + deviceName(offer.deviceId),
        trailing: offer.encrypted ? "Encrypted" : "Invitation",
        role: offer.encrypted ? "warning" : "accent", offer: offer}));
}

function deviceDisplay(device, fresh) {
    return !fresh ? {label: "Unknown", role: "muted", help: "Current connection unavailable; values are last reported"}
        : device.paused ? {label: "Paused", role: "warning", help: "Connections and synchronization are paused"}
        : device.connected ? {label: "Connected", role: "success", help: "Available for synchronization"}
        : {label: "Disconnected", role: "muted", help: "Waiting for the remote device to connect"};
}

// Omarchy's card words and colours (ii roles: success, warning, danger, muted).
function folderName(folder) {
    var trimmed = String(folder.path || "").replace(/\/+$/, "");
    if (String(folder.path || "").charAt(0) === "/" && trimmed === "")
        return "/";
    return trimmed.split("/").pop() || String(folder.label || folder.id || "Unnamed folder");
}

function hasErrors(folder) {
    var s = folder && folder.status || {};
    return !!(s.error || s.pullErrors > 0 || (s.errors || []).length || s.state === "error");
}

function folderStatus(folder, fresh, active, rescanning) {
    if (!folder || !fresh) return "UNKNOWN";
    if (folder.paused) return "UNLINKED";
    var s = folder.status || {};
    if (hasErrors(folder)) return "ERROR";
    var syncing = s.needTotalItems > 0 || s.state === "syncing" || !!active;
    if (rescanning || String(s.state).indexOf("scan") === 0)
        return syncing ? "SCAN+SYNC" : "SCANNING";
    if (syncing) return "SYNCING";
    return s.state === "idle" ? "SYNCED" : "UNKNOWN";
}

function folderStateRole(state) {
    if (state === "SYNCED") return "success";
    if (state === "ERROR") return "danger";
    if (["UNLINKED", "SCANNING", "SCAN+SYNC", "SYNCING"].indexOf(state) >= 0) return "warning";
    return "muted";
}

function folderMeta(folder, fresh, localDeviceId, rescanning) {
    if (!folder) return "";
    var s = folder.status || {};
    var suffix = folder.label && folder.label !== folderName(folder) ? " · " + folder.label : "";
    if (!fresh) return "Last reported: " + (s.globalFiles || 0) + " files · " + bytes(s.globalBytes) + suffix;
    if (hasErrors(folder))
        return (s.error || ((s.errors || [])[0] || {}).error || "Folder needs attention") + suffix;
    if (folder.paused) return "Syncing paused" + suffix;
    if (rescanning || String(s.state).indexOf("scan") === 0) return "Scanning local changes" + suffix;
    if (s.needTotalItems > 0 || s.state === "syncing")
        return s.needTotalItems + " item" + (s.needTotalItems === 1 ? "" : "s") + " remaining"
            + (s.needBytes > 0 ? " · " + bytes(s.needBytes) : "") + suffix;
    var localOnly = !(folder.devices || []).some(d => d.id && d.id !== localDeviceId);
    return (s.globalFiles || 0) + " files · " + (localOnly ? "local only" : bytes(s.globalBytes));
}

function deviceStatus(device, fresh) {
    if (!device) return "";
    return !fresh ? "UNKNOWN" : device.paused ? "PAUSED" : device.connected ? "CONNECTED" : "DISCONNECTED";
}

function deviceStateRole(state) {
    return state === "CONNECTED" ? "success" : state === "PAUSED" ? "warning" : "muted";
}

// Omarchy's choice between the saved preference and systemd's autostart state.
function driftDecision(config, lifecycle) {
    var unit = String(lifecycle && lifecycle.unitFileState || "");
    var active = String(lifecycle && lifecycle.activeState || "");
    if (config === unit || (unit !== "enabled" && unit !== "disabled") || (active !== "active" && active !== "inactive"))
        return null;
    var preferred = active === "active" ? "enabled" : "disabled";
    var system = {side: "system", value: config, label: (config === "enabled" ? "Enable" : "Disable") + " systemd autostart"};
    var host = {side: "config", value: unit, label: "Set Syncthing config to " + unit};
    if (system.value === preferred)
        system.label += " (preferred)";
    else
        host.label += " (preferred)";
    return {
        first: system.value === preferred ? system : host,
        second: system.value === preferred ? host : system,
        message: "Syncthing config (" + config + ") differs from its systemd autostart setting (" + unit + ").\n\nPlease choose:"
    };
}

// Omarchy's header line: a stopped service says so instead of an error.
function serviceStopped(service) {
    return !!service && !!service.core && service.core.protocolReady === true
        && service.canControlService === true && !service.online
        && !!service.lifecycle && service.lifecycle.active === false;
}

function serviceError(service) {
    return String(service.actionError || (!serviceStopped(service) ? service.lastError : "") || "");
}

function connectionMessage(service) {
    if (serviceStopped(service))
        return "Syncing stopped";
    return service.online ? "" : String(service.summaryText || "Syncthing unavailable");
}

// Omarchy's list fields show their selection, or a placeholder when empty.
function selectionSummary(options, ids, empty) {
    var names = (options || []).filter(row => (ids || []).indexOf(row.id) >= 0).map(row => row.label);
    return names.length ? names.join(", ") : empty;
}
