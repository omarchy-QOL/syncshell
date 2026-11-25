import QtQuick
import QtQuick.Layouts
import qs.Common
import "../models/PanelModel.js" as Model

SharedWidgetCard {
    id: root
    required property var controller
    readonly property var device: controller.device
    readonly property bool paused: !!device && device.paused
    readonly property int sharedCount: device && controller.service ? controller.service.folderIdsForDevice(device.id).length : 0
    readonly property int totalCount: controller.service ? controller.service.folders.length : 0
    function rate(key) {
        return device && controller.fresh ? Model.bytes(device[key]) + "/s" : "Unknown";
    }

    iconName: "computer"
    title: device ? device.name || "Unnamed device" : "No remote device"
    titleHelp: "Open this device in the Web UI"
    titleEnabled: !!device && !!controller.service && controller.service.online
    onTitleClicked: controller.service.openWebUi()
    idValue: device ? device.id : ""
    idHelp: "Copy device ID"
    onIdCopied: controller.showNotice("Remote device ID copied", 5000)
    stateText: Model.deviceStatus(device, controller.fresh)
    stateColor: Theme[Model.deviceStateRole(stateText)]
    actionIcon: paused ? "play_arrow" : "pause"
    actionText: paused ? "Resume" : "Pause"
    actionBusyText: paused ? "Resuming" : "Pausing"
    actionHelp: paused ? "Resume synchronization with this device" : "Pause synchronization with this device"
    actionBusy: !!device && !!controller.service && controller.service.busy && ["device.pause", "device.resume"].indexOf(controller.service._actionName) >= 0 && controller.service._actionTargetId === device.id
    actionEnabled: !!device && controller.fresh && !controller.busy
    onActionClicked: controller.service.setDevicePaused(device.id, !device.paused, device.name)

    // Three lines always: empty ones are placeholders, so nothing moves.
    SharedWidgetDetailLine {
        iconName: root.device ? "folder" : ""
        text: root.device ? root.sharedCount + "/" + root.totalCount + " folder" + (root.totalCount === 1 ? "" : "s") + " shared" : "Add a remote device to share folders."
    }
    RowLayout {
        opacity: root.device ? 1 : 0
        Layout.fillWidth: true
        // Omarchy's rates sit side by side, 10 px apart.
        spacing: 10
        SharedWidgetDetailLine {
            fill: false
            iconName: "download"
            text: root.rate("downloadBps")
        }
        SharedWidgetDetailLine {
            fill: false
            iconName: "upload"
            text: root.rate("uploadBps")
        }
        Item {
            Layout.fillWidth: true
        }
    }
    SharedWidgetDetailLine {
        opacity: root.device ? 1 : 0
        iconName: "lan"
        text: root.device ? root.device.address || "Address unavailable" : ""
        elide: Text.ElideMiddle
    }
}
