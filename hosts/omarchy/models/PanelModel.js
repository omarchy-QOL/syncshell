.pragma library
.import "../../../shared/Paths.js" as Paths

function pathLabel(path) {
    var value = String(path || "").replace(/\/+$/, "");
    if (String(path || "").charAt(0) === "/" && value === "")
        return "/";
    var parts = value.split("/");
    return parts.length > 0 && parts[parts.length - 1] ? parts[parts.length - 1] : "Folder";
}

function pathParentName(path, homePath) {
    var value = Paths.resolveFolderPath(path, homePath).replace(/\/+$/, "");
    if (!value || value === "/")
        return "/";
    var parts = value.split("/");
    parts.pop();
    return parts.length > 0 && parts[parts.length - 1] ? parts[parts.length - 1] : "/";
}

function buildFolderRows(syncthing, homePath) {
    var rows = [];
    var source = syncthing && syncthing.folders ? syncthing.folders : [];
    var statuses = syncthing && syncthing.folderStatuses ? syncthing.folderStatuses : ({});
    for (let i = 0; i < source.length; i++) {
        let folder = source[i] || ({});
        let id = String(folder.id || "");
        let status = statuses[id] || ({});
        let state = String(status.state || "unknown");
        let errorCount = Math.max(Number(status.errors || 0), Number(status.pullErrors || 0));
        let needItems = Number(status.needTotalItems || 0);
        let configuredLabel = String(folder.label || "");
        let folderDevices = folder.devices || [];
        let sharedDeviceCount = 0;
        for (let j = 0; j < folderDevices.length; j++) {
            let deviceId = String((folderDevices[j] || {}).deviceID || "");
            if (deviceId && (!syncthing || deviceId !== syncthing.localDeviceId)) {
                sharedDeviceCount++;
            }
        }
        rows.push({
            id: id,
            label: pathLabel(Paths.resolveFolderPath(folder.path, homePath)) || configuredLabel || id || "Unnamed folder",
            configuredLabel: configuredLabel,
            markerName: String(folder.markerName || ".stfolder"),
            path: String(folder.path || ""),
            state: state,
            error: String(status.error || ""),
            errorDetails: status.errorDetails || [],
            errorCount: errorCount,
            problem: state === "error" || !!status.error || errorCount > 0,
            syncing: needItems > 0 || state === "syncing",
            scanning: state.indexOf("scan") === 0,
            paused: !!folder.paused,
            devices: folderDevices,
            sharedDeviceCount: sharedDeviceCount,
            needItems: needItems,
            needBytes: Number(status.needBytes || 0),
            globalFiles: Number(status.globalFiles || 0),
            globalBytes: Number(status.globalBytes || 0)
        });
    }
    return rows;
}

function total(rows, key) {
    var value = 0;
    for (let i = 0; i < rows.length; i++)
        value += Number(rows[i][key] || 0);
    return value;
}

function stateCount(rows, key) {
    var count = 0;
    for (let i = 0; i < rows.length; i++) {
        if (rows[i][key])
            count++;
    }
    return count;
}

function formatCount(value) {
    var count = Math.max(0, Number(value || 0));
    if (count >= 1000000)
        return (count / 1000000).toFixed(1) + "m";
    if (count >= 1000)
        return (count / 1000).toFixed(count >= 10000 ? 0 : 1) + "k";
    return String(Math.round(count));
}

function formatBytes(value) {
    var bytes = Math.max(0, Number(value || 0));
    var units = ["B", "KiB", "MiB", "GiB", "TiB"];
    var unit = 0;
    while (bytes >= 1024 && unit < units.length - 1) {
        bytes /= 1024;
        unit++;
    }
    return (unit === 0 ? String(Math.round(bytes)) : bytes.toFixed(bytes >= 10 ? 0 : 1)) + " " + units[unit];
}

function folderErrorText(folder) {
    if (!folder || !folder.problem)
        return "";
    var groups = Object.create(null);
    var errors = folder.errorDetails || [];
    for (let i = 0; i < errors.length; i++) {
        let error = errors[i];
        if (!groups[error.error])
            groups[error.error] = [];
        groups[error.error].push(error.path);
    }
    var messages = Object.keys(groups).map(function (reason) {
        return reason + "\n\n" + groups[reason].join("\n");
    });
    if (folder.error)
        messages.unshift(folder.error);
    return messages.join("\n\n") || "Syncthing reported no error details.";
}

function folderMeta(folder, rescanning) {
    // A row being torn down, for example while the service reloads, has no folder.
    if (!folder)
        return "";
    var suffix = folder.configuredLabel && folder.configuredLabel !== folder.label ? " · " + folder.configuredLabel : "";
    if (folder.problem) {
        let firstError = (folder.errorDetails || [])[0];
        return (folder.error || (firstError && firstError.error) || "Folder needs attention") + suffix;
    }
    if (folder.paused)
        return "Syncing paused" + suffix;
    if (rescanning)
        return "Scanning local changes" + suffix;
    if (folder.syncing) {
        let remaining = formatCount(folder.needItems) + " item" + (folder.needItems === 1 ? "" : "s") + " remaining";
        return folder.needBytes > 0 ? remaining + " · " + formatBytes(folder.needBytes) + suffix : remaining + suffix;
    }
    if (folder.sharedDeviceCount === 0)
        return formatCount(folder.globalFiles) + " files · local only";
    return formatCount(folder.globalFiles) + " files · " + formatBytes(folder.globalBytes);
}

function folderState(folder, recentlyLinkedFolderId, hasActivity, rescanning) {
    if (!folder)
        return "UNKNOWN";
    if (folder.paused)
        return "UNLINKED";
    if (folder.problem)
        return "ERROR";
    if (rescanning) {
        if (folder.syncing || hasActivity)
            return "SCAN+SYNC";
        return "SCANNING";
    }
    if (recentlyLinkedFolderId === folder.id)
        return "LINKED";
    if (folder.syncing || hasActivity)
        return "SYNCING";
    return "SYNCED";
}

function folderStateGroup(state) {
    if (state === "SYNCING" || state === "SCANNING" || state === "SCAN+SYNC")
        return "active";
    if (state === "ERROR")
        return "errors";
    if (state === "UNLINKED")
        return "paused";
    if (state === "UNKNOWN")
        return "unknown";
    return "ready";
}

function folderStateHelpText(state) {
    if (state === "LINKED")
        return "LINKED · Newly linked";
    if (state === "SYNCING")
        return "SYNCING · Applying changes";
    if (state === "SCANNING")
        return "SCANNING · Rescanning local files";
    if (state === "SCAN+SYNC")
        return "SCAN+SYNC · Rescanning and syncing";
    if (state === "UNLINKED")
        return "UNLINKED · Syncing paused";
    if (state === "UNKNOWN")
        return "UNKNOWN · Status unavailable";
    if (state === "ERROR")
        return "ERROR · Needs attention";
    return "SYNCED · Up to date";
}

function sortFolderOptions(options, mode) {
    var selectedMode = mode === "active" || mode === "errors" ? mode : "name";
    var sorted = (options || []).slice();
    sorted.sort(function (left, right) {
        var leftPriority = selectedMode !== "name" && left.group === selectedMode ? 0 : 1;
        var rightPriority = selectedMode !== "name" && right.group === selectedMode ? 0 : 1;
        if (leftPriority !== rightPriority)
            return leftPriority - rightPriority;
        var leftLabel = String(left.label || "").toLowerCase();
        var rightLabel = String(right.label || "").toLowerCase();
        if (leftLabel < rightLabel)
            return -1;
        if (leftLabel > rightLabel)
            return 1;
        var leftValue = String(left.value || "");
        var rightValue = String(right.value || "");
        return leftValue < rightValue ? -1 : (leftValue > rightValue ? 1 : 0);
    });
    return sorted;
}

function folderById(rows, folderId) {
    for (let i = 0; i < rows.length; i++) {
        if (rows[i].id === folderId)
            return rows[i];
    }
    return null;
}

function folderOptions(rows, homePath) {
    var options = [];
    for (let i = 0; i < rows.length; i++) {
        let duplicate = false;
        for (let j = 0; j < rows.length; j++) {
            if (i !== j && rows[j].label === rows[i].label)
                duplicate = true;
        }
        let label = rows[i].label;
        if (duplicate)
            label += " (" + pathParentName(rows[i].path, homePath) + ")";
        options.push({
            value: rows[i].id,
            label: label
        });
    }
    return options;
}

function deviceName(devices, deviceId) {
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        if (String(device.deviceID || "") === String(deviceId || "")) {
            return String(device.name || "Device " + String(device.deviceID || "").slice(0, 7));
        }
    }
    return "Unknown device";
}

function localDeviceName(syncthing, fallback) {
    var displayName = String(syncthing && syncthing.displayDeviceName || "");
    if (displayName)
        return displayName;
    var id = String(syncthing && syncthing.localDeviceId || "");
    var devices = syncthing && syncthing.devices ? syncthing.devices : [];
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        if (String(device.deviceID || "") === id && device.name) {
            return String(device.name);
        }
    }
    return String(fallback || "This device");
}

function deviceOptions(syncthing) {
    var options = [];
    var devices = syncthing && syncthing.devices ? syncthing.devices : [];
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        let id = String(device.deviceID || "");
        if (!id || id === syncthing.localDeviceId)
            continue;
        options.push({
            value: id,
            label: String(device.name || "Device " + id.slice(0, 7)),
            description: device.untrusted ? "Encrypted sharing requires the Web UI" : "Will receive a folder share offer"
        });
    }
    return options;
}

function shortDeviceId(deviceId) {
    return String(deviceId || "").split("-")[0];
}

function remoteDeviceRows(syncthing) {
    var rows = [];
    var devices = syncthing && syncthing.devices ? syncthing.devices : [];
    var folders = syncthing && syncthing.folders ? syncthing.folders : [];
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        let id = String(device.deviceID || "");
        if (!id || id === syncthing.localDeviceId)
            continue;
        let folderIds = [];
        let remoteFolderStates = ({});
        for (let j = 0; j < folders.length; j++) {
            let members = folders[j].devices || [];
            for (let k = 0; k < members.length; k++) {
                if (String((members[k] || {}).deviceID || "") === id) {
                    folderIds.push(String(folders[j].id || ""));
                    remoteFolderStates[String(folders[j].id || "")] =
                        syncthing.statusFresh && device.connected && !device.paused
                        ? String(members[k].remoteState || "unknown") : "unknown";
                    break;
                }
            }
        }
        let name = String(device.name || "Device " + shortDeviceId(id));
        let count = folderIds.length;
        rows.push({
            id: id,
            name: name,
            address: String(device.address || ""),
            paused: device.paused === true,
            connected: device.connected === true,
            downloadBps: Number(device.downloadBps || 0),
            uploadBps: Number(device.uploadBps || 0),
            folderIds: folderIds,
            remoteFolderStates: remoteFolderStates,
            label: name + " · " + count + " folder" + (count === 1 ? "" : "s")
        });
    }
    return rows;
}

function pendingDeviceRows(syncthing) {
    var rows = [];
    var devices = syncthing && syncthing.pendingDevices ? syncthing.pendingDevices : [];
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        let id = String(device.id || "");
        if (!id)
            continue;
        let shortId = shortDeviceId(id);
        let name = String(device.name || "");
        rows.push({
            id: id,
            name: name,
            address: String(device.address || ""),
            shortId: shortId,
            label: String(name || shortId) + " (" + shortId + ") wants to connect"
        });
    }
    return rows;
}

function nearbyDeviceOptions(syncthing) {
    var options = [
        {
            value: "",
            label: "Custom Device ID"
        }
    ];
    var devices = syncthing && syncthing.nearbyDevices ? syncthing.nearbyDevices : [];
    for (let i = 0; i < devices.length; i++) {
        let device = devices[i] || ({});
        let id = String(device.id || "");
        if (!id)
            continue;
        let addresses = device.addresses || [];
        options.push({
            value: id,
            label: shortDeviceId(id) + (addresses.length > 0 ? " · " + String(addresses[0]) : "")
        });
    }
    return options;
}

function hasEncryptedOffer(offeredBy) {
    return Object.keys(offeredBy).some(function (deviceId) {
        var offer = offeredBy[deviceId] || ({});
        return offer.receiveEncrypted === true || offer.remoteEncrypted === true;
    });
}

function pendingOfferOptions(syncthing) {
    var options = [];
    var pending = syncthing && syncthing.pendingFolders ? syncthing.pendingFolders : ({});
    var ids = Object.keys(pending);
    var devices = syncthing && syncthing.devices ? syncthing.devices : [];
    for (let i = 0; i < ids.length; i++) {
        let offeredBy = (pending[ids[i]] || {}).offeredBy || ({});
        let deviceIds = Object.keys(offeredBy);
        if (hasEncryptedOffer(offeredBy))
            continue;
        for (let offerIndex = 0; offerIndex < deviceIds.length; offerIndex++) {
            let offer = offeredBy[deviceIds[offerIndex]] || ({});
            options.push({
                value: JSON.stringify([ids[i], deviceIds[offerIndex]]),
                label: String(offer.label || ids[i]),
                trailingText: "(by " + deviceName(devices, deviceIds[offerIndex]) + ")"
            });
        }
    }
    return options;
}

function encryptedPendingOfferCount(syncthing) {
    var count = 0;
    var pending = syncthing && syncthing.pendingFolders ? syncthing.pendingFolders : ({});
    var ids = Object.keys(pending);
    for (let i = 0; i < ids.length; i++) {
        let offeredBy = (pending[ids[i]] || {}).offeredBy || ({});
        if (hasEncryptedOffer(offeredBy))
            count++;
    }
    return count;
}
