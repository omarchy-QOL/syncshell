import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

// Omarchy's header: status icon, "Syncthing" with the device name and its ID
// copy, the service switch; the status or error line, a passing notice, then
// the folder, device and tracked totals.
ColumnLayout {
    id: root
    required property var style
    required property var controller
    readonly property var service: controller.service
    readonly property bool fresh: service.online && service.connection.fresh
    readonly property bool canControl: service.canControlService === true
    spacing: 4
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        SharedWidgetMonoIcon {
            style: root.style
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            monochrome: root.service.monochromeIcon === true
            opacity: root.service.online ? 1 : 0.5
            source: Qt.resolvedUrl("../../../assets/" + (monochrome ? "mono/" : "")
                + "status-" + Model.iconVariant(root.service) + ".svg")
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            SharedWidgetNativeText {
                style: root.style
                text: "Syncthing"
                size: "title"
                strong: true
            }
            RowLayout {
                spacing: 2
                SharedWidgetCaption {
                    style: root.style
                    text: root.service.deviceName(root.service.localDeviceId) || "This device"
                }
                SharedWidgetIdCopyButton {
                    id: ownId
                    controller: root.controller
                    style: root.style
                    value: root.service.localDeviceId
                    notice: "Device ID copied"
                }
                // Omarchy's chip names what the glyph copies.
                SharedWidgetCaption {
                    style: root.style
                    text: "device ID"
                    TapHandler {
                        onTapped: ownId.clicked(ownId)
                    }
                }
            }
        }
        Item {
            Layout.fillWidth: true
        }
        // Omarchy hides the switch when this host may not control the service.
        Loader {
            id: serviceSwitch
            objectName: "service-switch"
            visible: root.canControl
            active: visible
            sourceComponent: root.style.toggle
            Binding {
                target: serviceSwitch.item
                property: "checked"
                value: root.service.lifecycle.active === true
            }
            Binding {
                target: serviceSwitch.item
                property: "enabled"
                value: root.canControl && !root.controller.blocked
            }
            Connections {
                target: serviceSwitch.item
                function onToggled() {
                    var start = root.service.lifecycle.active !== true;
                    root.service.runAction(start ? "lifecycle.start" : "lifecycle.stop", {},
                        start ? "Syncthing started" : "Syncthing stopped", "");
                }
            }
        }
    }
    SharedWidgetNativeText {
        objectName: "connection-error"
        style: root.style
        Layout.fillWidth: true
        readonly property string error: Model.serviceError(root.service)
        text: error || Model.connectionMessage(root.service)
        tone: error ? "danger" : "muted"
        visible: text !== ""
    }
    // Omarchy's passing notice, green, under the status.
    SharedWidgetNativeText {
        objectName: "action-notice"
        style: root.style
        Layout.fillWidth: true
        text: root.service.actionNotice
        tone: "success"
        visible: text !== ""
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Folders"
        value: String(root.service.folderCount)
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Devices"
        value: root.fresh ? root.service.connectedDeviceCount + " of " + root.service.deviceCount + " connected" : "Connection unknown"
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        objectName: "tracked-totals"
        label: "Tracked"
        value: root.controller.tracked.files + " files · " + Model.bytes(root.controller.tracked.bytes)
            + (root.fresh ? "" : " (last reported)")
    }
}
