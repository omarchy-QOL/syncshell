.pragma library

function actionDescription(action, args, target) {
    var label = target || args.folderId || args.deviceId || "Syncthing";
    var descriptions = {
        "folder.pause": ["Pause folder", "Pausing", "Paused " + label],
        "folder.resume": ["Resume folder", "Resuming", "Resumed " + label],
        "folder.forget": ["Forget folder", "Forgetting", "Forgot " + label + "; files were kept"],
        "folder.add-existing": [args.createDirectory ? "Create directory and add" : "Add folder", "Adding folder", "Added " + label],
        "folder.set-sharing": ["Save sharing", "Saving sharing", "Updated sharing for " + label],
        "device.add": ["Add device", "Adding device", "Added " + label],
        "device.remove": ["Remove device", "Removing device", "Removed " + label + "; files were kept"],
        "device.pause": ["Pause device", "Pausing device", "Paused " + label],
        "device.resume": ["Resume device", "Resuming device", "Resumed " + label],
        "device.remove-folder-shares": ["Remove selected shares", "Removing shares", "Removed " + (args.folderIds || []).length + " shares from " + label + "; files were kept"],
        "device.dismiss-pending": ["Dismiss invitation", "Dismissing", "Dismissed invitation from " + label],
        "folder.dismiss-pending": ["Dismiss invitation", "Dismissing", "Dismissed " + label + " from " + (args.pendingDeviceId || "")],
        "webui.remove-profile": ["Restore default and clean up", "Cleaning up profiles", "Restored default UI; owned profiles removed"],
        "lifecycle.start": ["Start Syncthing", "Starting Syncthing", "Started Syncthing"],
        "lifecycle.stop": ["Stop Syncthing", "Stopping Syncthing", "Stopped Syncthing"],
        "lifecycle.enable": ["Enable on login", "Enabling service", "Enabled Syncthing on login"],
        "lifecycle.disable": ["Disable on login", "Disabling service", "Disabled Syncthing on login"]
    };
    var value = descriptions[action] || ["Apply", "Applying", "Updated " + label];
    // Omarchy answers its confirmations Yes or No; only a new directory is
    // created and added explicitly.
    var create = action === "folder.add-existing" && args.createDirectory;
    return {label: create ? "Create and add" : "Yes", cancel: create ? "Cancel" : "No", busy: value[1], success: value[2],
        destructive: ["folder.forget", "device.remove", "device.remove-folder-shares", "lifecycle.stop", "lifecycle.disable", "webui.remove-profile"].indexOf(action) >= 0};
}
