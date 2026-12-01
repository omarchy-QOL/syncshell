import QtQuick
import QtQuick.Layouts

// Omarchy's pending requests: a caption, one selector, accept and reject.
// Folder offers and device requests differ only in their rows and actions;
// each tab shows its own kind.
ColumnLayout {
    id: root
    required property var style
    required property var controller
    property string kind: "folders"
    readonly property var service: controller.service
    readonly property bool folders: kind === "folders"
    readonly property var device: controller.pendingDevice
    readonly property var offer: controller.selectedOffer ? controller.selectedOffer.offer : null
    readonly property bool encrypted: !!offer && offer.encrypted
    readonly property int count: folders ? controller.offerRows.length : service.pendingDevices.length
    visible: count > 0
    spacing: 4
    SharedWidgetCaption {
        style: root.style
        text: root.folders ? "PENDING FOLDER REQUESTS" : "PENDING DEVICE REQUESTS"
        strong: true
    }
    SharedWidgetToolbar {
        SharedWidgetDropdown {
            style: root.style
            controller: root.controller
            Layout.fillWidth: true
            selectorKey: root.folders ? "pending-folders" : "pending-devices"
            label: root.folders ? (root.controller.selectedOffer ? root.controller.selectedOffer.label : "No pending requests")
                : (root.device ? root.device.name || root.device.id : "No pending requests")
            selectedId: root.folders ? root.controller.pendingOfferId : root.controller.pendingDeviceId
            options: root.folders ? root.controller.offerRows : root.service.pendingDevices.map(device => ({id: device.id,
                label: device.name || device.id, description: device.id + " · " + (device.address || "Address not reported")}))
            onChosen: id => {
                if (root.folders) root.controller.pendingOfferId = id;
                else root.controller.pendingDeviceId = id;
            }
        }
        SharedWidgetIconButton {
            objectName: root.folders ? "accept-pending-folder" : "accept-pending-device"
            style: root.style
            text: root.folders ? (root.encrypted ? "Open Web UI" : "Accept folder") : "Accept device"
            actionIcon: "check"
            tone: "success"
            help: root.folders ? (root.encrypted ? "Open Web UI to set up this encrypted share" : "Accept folder request") : "Accept device request"
            enabled: (root.folders ? root.offer !== null : root.device !== null) && root.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                if (root.folders) root.controller.addFolder(root.offer);
                else root.controller.addDevice(root.device, true);
            }
        }
        SharedWidgetIconButton {
            objectName: root.folders ? "dismiss-pending-folder" : "dismiss-pending-device"
            style: root.style
            text: root.folders ? "Reject folder" : "Reject device"
            actionIcon: "close"
            tone: "danger"
            help: root.folders ? "Reject folder request" : "Reject device request"
            enabled: (root.folders ? root.offer !== null : root.device !== null) && root.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                if (root.folders)
                    root.controller.ask("folder.dismiss-pending", {folderId: root.offer.folderId, pendingDeviceId: root.offer.deviceId},
                        "Reject folder request for " + (root.offer.label || root.offer.folderId) + " (by " + root.service.deviceName(root.offer.deviceId) + ")?",
                        "The folder is not added, and this device will not offer it again.");
                else
                    root.controller.ask("device.dismiss-pending", {deviceId: root.device.id},
                        "Dismiss pending request from " + (root.device.name || root.device.id) + "?", "It can reappear if the device connects again.");
            }
        }
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: root.encrypted
        text: "Encrypted or untrusted shares require setup in Web UI."
        muted: false
        tone: "warning"
    }
}
