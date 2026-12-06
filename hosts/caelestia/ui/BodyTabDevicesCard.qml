pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components.controls
import qs.services
import "."
import "../models/PanelModel.js" as Model

// Omarchy's outlined device card on the shared template: shares, rates and
// address beside Pause.
SharedWidgetCard {
    id: root
    required property var controller
    readonly property var device: controller.device
    readonly property int sharedCount: device ? controller.service.folderIdsForDevice(device.id).length : 0
    readonly property int totalCount: controller.service.folders.length
    function rate(key) {
        return device && controller.fresh ? Model.bytes(device[key]) + "/s" : "Unknown";
    }
    icon: "computer"
    title: device ? device.name || "Unnamed device" : "No remote device"
    titleHelp: "Open this device in the Web UI"
    titleEnabled: !!device && controller.service.online
    idValue: device ? device.id : ""
    idHelp: "Copy device ID"
    stateCaption: Model.deviceStatus(device, controller.fresh)
    stateColour: Model.statusColour(Colours.palette, Model.deviceStateRole(stateCaption))
    onTitleClicked: controller.service.openWebUi()
    onIdCopied: controller.showNotice("Remote device ID copied", 5000)
    // Three lines always: empty ones are placeholders, so nothing moves.
    SharedWidgetDetailLine {
        icon: root.device ? "folder" : ""
        text: root.device ? root.sharedCount + "/" + root.totalCount + " folder" + (root.totalCount === 1 ? "" : "s") + " shared" : "Add a remote device to share folders."
    }
    RowLayout {
        Layout.fillWidth: true
        opacity: root.device ? 1 : 0
        // Omarchy's rates sit side by side, 10 px apart.
        spacing: 10
        SharedWidgetDetailLine {
            Layout.fillWidth: false
            icon: "download"
            text: root.rate("downloadBps")
        }
        SharedWidgetDetailLine {
            icon: "upload"
            text: root.rate("uploadBps")
        }
    }
    SharedWidgetDetailLine {
        opacity: root.device ? 1 : 0
        icon: "lan"
        text: root.device ? root.device.address || "Address unavailable" : " "
    }
    action: SharedWidgetTextButton {
        implicitWidth: root.sideWidth
        visible: !!root.device
        readonly property bool paused: !!root.device?.paused
        icon: paused ? "play_arrow" : "pause"
        caption: paused ? "Resume" : "Pause"
        busyCaption: paused ? "Resuming..." : "Pausing..."
        help: paused ? "Resume synchronization with this device" : "Pause synchronization with this device"
        busy: root.controller.service.busy && ["device.pause", "device.resume"].includes(root.controller.service._actionName) && root.controller.service._actionTargetId === root.device?.id
        disabled: !root.device || !root.controller.fresh || root.controller.busy
        onClicked: root.controller.send(paused ? "device.resume" : "device.pause", {
            deviceId: root.device.id,
            deviceName: root.device.name || ""
        })
    }
}
