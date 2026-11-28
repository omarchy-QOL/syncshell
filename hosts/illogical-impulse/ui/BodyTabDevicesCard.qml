import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

// Omarchy's device card: name, copy, state chip; shares, rates and address
// rows beside Pause or Resume.
SharedWidgetCard {
    id: root
    required property var device
    readonly property var service: controller.service
    readonly property bool fresh: service.online && service.connection.fresh
    readonly property int sharedCount: service.folders.filter(folder => (folder.devices || []).some(member => member.id === device.id)).length
    readonly property int totalCount: service.folders.length
    function rate(key) {
        return fresh ? Model.bytes(device[key]) + "/s" : "Unknown";
    }

    title: device.name || "Unnamed device"
    titleHelp: "Open this device in the Web UI"
    titleEnabled: service.online && !controller.blocked
    onTitleClicked: service.runAction("webui.open", {deviceId: device.id}, "", device.id)
    idValue: device.id
    stateText: Model.deviceStatus(device, fresh)
    stateRole: Model.deviceStateRole(stateText)
    actionName: "device-pause"
    actionText: device.paused ? "Resume" : "Pause"
    actionBusyText: device.paused ? "Resuming" : "Pausing"
    actionHelp: device.paused ? "Resume synchronization with this device" : "Pause synchronization with this device"
    actionBusy: service.busy && ["device.pause", "device.resume"].indexOf(service._actionName) >= 0 && service._actionTargetId === device.id
    actionEnabled: fresh && !controller.blocked
    onActionClicked: source => {
        controller.rememberTrigger(source);
        controller.ask(device.paused ? "device.resume" : "device.pause", {deviceId: device.id},
            (device.paused ? "Resume " : "Pause ") + device.name + "?", device.id);
    }

    SharedWidgetDetailLine {
        style: root.style
        text: root.sharedCount + "/" + root.totalCount + " folder" + (root.totalCount === 1 ? "" : "s") + " shared"
    }
    RowLayout {
        Layout.fillWidth: true
        // Omarchy's rates sit side by side, 10 px apart.
        spacing: 10
        SharedWidgetDetailLine {
            style: root.style
            fill: false
            text: "Down " + root.rate("downloadBps")
        }
        SharedWidgetDetailLine {
            style: root.style
            fill: false
            text: "Up " + root.rate("uploadBps")
        }
        Item {
            Layout.fillWidth: true
        }
    }
    SharedWidgetDetailLine {
        style: root.style
        text: root.device.address || "Address unavailable"
        elide: Text.ElideMiddle
        tooltip: text
    }
}
