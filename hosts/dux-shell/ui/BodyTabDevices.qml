import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

ColumnLayout {
    id: root
    required property var controller
    property var parentPopout: null
    spacing: Theme.spacingS
    readonly property var pendingRows: controller.service ? controller.service.pendingDevices : []
    function focusSelector() {
        selector.focusTrigger();
    }
    SharedWidgetToolbar {
        selector: SharedWidgetDropdown {
            id: selector
            Layout.fillWidth: true
            searchOwner: root.controller
            searchKey: "deviceSearch"
            options: root.controller.deviceOptions
            value: root.controller.selectedDeviceId
            placeholder: "No remote device"
            parentPopout: root.parentPopout
            onSelected: value => root.controller.selectedDeviceId = value
        }
        SharedWidgetIconButton {
            iconName: "add"
            help: "Add device"
            enabled: root.controller.fresh && !root.controller.busy
            onClicked: root.controller.begin("add-device", {}, this)
        }
        SharedWidgetIconButton {
            iconName: "folder_shared"
            help: "View folder shared\nwith selected device"
            enabled: !!root.controller.device && root.controller.fresh && !root.controller.busy
            onClicked: root.controller.begin("device-folders", root.controller.device, this)
        }
        SharedWidgetIconButton {
            iconName: "close"
            danger: true
            help: "Remove selected device"
            enabled: !!root.controller.device && root.controller.fresh && !root.controller.busy
            onClicked: root.controller.requestConfirmation("device.remove", root.controller.device, this)
        }
    }
    BodyTabDevicesCard {
        Layout.fillWidth: true
        controller: root.controller
    }
    // Omarchy's pending requests: one selector with accept and dismiss.
    BodyPendingRequests {
        title: "Pending device requests"
        rows: root.pendingRows
        options: root.pendingRows.map(device => ({
                    value: device.id,
                    label: device.name || device.id,
                    description: [device.address, device.id].filter(Boolean).join(" · ")
                }))
        enabled: root.controller.fresh && !root.controller.busy
        acceptHelp: "Accept remote device connection"
        rejectHelp: "Dismiss incoming device request"
        parentPopout: root.parentPopout
        onAccepted: (device, source) => root.controller.begin("accept-device", device, source)
        onRejected: (device, source) => root.controller.requestConfirmation("device.dismiss-pending", device, source)
    }
    // Spare tab height goes below everything, so both tabs keep one panel
    // height while the card stays as compact as Omarchy's.
    Item {
        Layout.fillHeight: true
    }
}
