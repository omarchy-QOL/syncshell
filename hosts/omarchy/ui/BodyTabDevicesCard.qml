import QtQuick
import qs.Commons
import qs.Commons as Commons

SharedWidgetCard {
    id: root

    property var device: ({})
    property bool online: false
    property bool mutationBusy: false
    required property color warning

    readonly property int sharedFolderCount: device && device.folderIds ? device.folderIds.length : 0
    readonly property int totalFolderCount: controller && controller.folderRows ? controller.folderRows.length : 0
    readonly property var keyboardRows: [[titleButton, copyIdButton], [actionButton]]

    signal editRequested
    signal pauseRequested(bool paused)

    function formatRate(value) {
        return controller.formatBytes(Math.max(0, Number(value || 0))) + "/s";
    }

    titleIcon: ""
    title: String(device.name || "Unnamed device")
    titleHelp: "Open this device in the Web UI"
    titleEnabled: online
    idValue: String(device.id || "")
    idNotice: "Remote device ID copied"
    idHelp: "Copy device ID"
    stateLabel: "DISCONNECTED"
    stateColor: Commons.Color.muted
    borderColor: device && device.paused ? warning : dim
    actionVisible: device
    actionIcon: device.paused ? "" : ""
    actionText: device.paused ? "RESUME" : "PAUSE"
    actionBusyText: device.paused ? "RESUMING" : "PAUSING"
    actionHelp: device.paused ? "Resume synchronization with this device" : "Pause synchronization with this device"
    actionBusyForeground: warning
    actionEnabled: online && !mutationBusy
    onTitleClicked: root.editRequested()
    onActionClicked: root.pauseRequested(!root.device.paused)

    SharedWidgetDetailLine {
        width: parent.width
        icon: ""
        value: root.sharedFolderCount + "/" + root.totalFolderCount + " folder" + (root.totalFolderCount === 1 ? "" : "s") + " shared"
        color: root.dim
        fontFamily: root.fontFamily
    }

    Row {
        width: parent.width
        spacing: Style.space(10)

        SharedWidgetDetailLine {
            icon: ""
            value: root.formatRate(root.device.downloadBps)
            color: root.dim
            fontFamily: root.fontFamily
        }

        SharedWidgetDetailLine {
            icon: ""
            value: root.formatRate(root.device.uploadBps)
            color: root.dim
            fontFamily: root.fontFamily
        }
    }

    SharedWidgetDetailLine {
        width: parent.width
        icon: ""
        value: String(root.device.address || "Address unavailable")
        color: root.dim
        fontFamily: root.fontFamily
        elide: Text.ElideLeft
    }
}
