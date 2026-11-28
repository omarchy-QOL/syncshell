import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var style
    required property var controller
    SharedWidgetToolbar {
        SharedWidgetDropdown {
            style: root.style
            controller: root.controller
            Layout.fillWidth: true
            selectorKey: "devices"
            label: root.controller.device ? root.controller.device.name || root.controller.device.id : "Choose device"
            selectedId: root.controller.deviceId
            options: root.controller.service.remoteDevices().map(device => {
                var status = Model.deviceDisplay(device, root.controller.service.online && root.controller.service.connection.fresh);
                return {id: device.id, label: device.name || device.id, description: device.id,
                    status: status.label, role: status.role, help: status.help};
            })
            onChosen: id => root.controller.deviceId = id
            visible: root.controller.service.remoteDevices().length > 0
        }
        // Omarchy's empty tab: the empty-state line takes the selector's place.
        SharedWidgetNativeText {
            style: root.style
            Layout.fillWidth: true
            visible: root.controller.service.remoteDevices().length === 0
            text: "No remote devices configured. Add a device or accept an invitation."
        }
        SharedWidgetIconButton {
            objectName: "add-device"
            style: root.style
            text: "Add device"
            actionIcon: "add"
            enabled: root.controller.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                root.controller.addDevice(null, false);
            }
        }
        SharedWidgetIconButton {
            objectName: "folders"
            visible: root.controller.service.remoteDevices().length > 0
            style: root.style
            text: "Shared folders"
            actionIcon: "folders"
            help: "View folder shared\nwith selected device"
            enabled: root.controller.device !== null && root.controller.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                root.controller.deviceFolders(root.controller.device);
            }
        }
        SharedWidgetIconButton {
            objectName: "remove-device"
            style: root.style
            text: "Remove device"
            actionIcon: "close"
            tone: "danger"
            help: "Remove selected device"
            enabled: root.controller.device !== null && root.controller.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                var device = root.controller.device;
                root.controller.ask("device.remove", {deviceId: device.id},
                    "Remove " + (device.name || device.id) + " from this device?",
                    "Folder sharing with it will be removed locally. Local folders and files remain. The other device is unchanged.");
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        active: root.controller.device !== null
        sourceComponent: BodyTabDevicesCard {
            style: root.style
            controller: root.controller
            device: root.controller.device
        }
    }
    // Omarchy's pending requests under the card.
    BodyPendingRequests {
        style: root.style
        controller: root.controller
        kind: "devices"
        Layout.fillWidth: true
    }
}
