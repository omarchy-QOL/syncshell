.pragma library
.import "PanelModel.js" as PanelModel

function folderDraft(offer) {
    return {folderId: offer ? offer.folderId : "", path: "", label: offer ? offer.label : "",
        deviceIds: offer ? [offer.deviceId] : [], pendingDeviceId: offer ? offer.deviceId : ""};
}

function folderValidation(draft, folders) {
    if (!/^[-A-Za-z0-9._]{1,128}$/.test(draft.folderId)) return "Enter a valid folder ID";
    if (!String(draft.path || "").trim()) return "Choose or enter a directory";
    if (PanelModel.byId(folders, draft.folderId)) return "This folder ID is already configured";
    if (draft.pendingDeviceId && (draft.deviceIds || []).indexOf(draft.pendingDeviceId) < 0)
        return "Keep the offering device selected to accept its invitation";
    return "";
}

function normalizeDeviceId(value) {
    return String(value || "").trim().toUpperCase();
}

function deviceValidation(value, localId, devices) {
    var id = normalizeDeviceId(value);
    if (!id) return "Enter a device ID or choose a nearby device";
    if (!/^[A-Z2-7]{7}(-[A-Z2-7]{7}){7}$/.test(id))
        return "Use eight groups of seven letters A-Z or digits 2-7, separated by hyphens";
    if (id === normalizeDeviceId(localId)) return "This ID belongs to this device";
    if ((devices || []).some(device => normalizeDeviceId(device.id) === id))
        return "This device is already configured";
    return "";
}
