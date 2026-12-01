import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var style
    required property var controller
    readonly property var service: controller.service
    BodyFormHeader {
        style: root.style
        Layout.fillWidth: true
        readonly property var device: root.service.device(root.controller.draft.deviceId)
        title: "Shared with " + (device ? device.name || device.id : "device")
        enabled: !root.controller.pending
        onCanceled: root.controller.discard()
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: root.service.folders.every(folder => !(folder.devices || []).some(member => member.id === root.controller.draft.deviceId))
        text: "No folders are currently shared with this device."
    }
    SharedWidgetNativeText {
        style: root.style
        text: "Existing shares"
    }
    SharedWidgetMultiSelect {
        id: choices
        enabled: !root.controller.blocked
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        selectorKey: "device-folders"
        showSummary: false
        label: options.length ? Model.selectionSummary(options, selectedIds, "No folders selected") : "No confirmed shares"
        help: "Unchecked folders stop sharing with this device"
        selectedIds: root.controller.draft.folderIds || []
        options: Model.deviceFolderOptions(root.service.folders, root.service.device(root.controller.draft.deviceId), root.service.online && root.service.connection.fresh, false)
        onChanged: ids => root.controller.edit("folderIds", ids)
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: "Unconfirmed shares (acceptance pending/device offline)"
    }
    SharedWidgetMultiSelect {
        style: root.style
        controller: root.controller
        enabled: !root.controller.blocked
        Layout.fillWidth: true
        selectorKey: "unconfirmed-device-folders"
        showSummary: false
        label: options.length ? Model.selectionSummary(options, selectedIds, "No folders selected") : "No unconfirmed shares"
        help: "Removing a share does not delete files"
        selectedIds: root.controller.draft.folderIds || []
        options: Model.deviceFolderOptions(root.service.folders, root.service.device(root.controller.draft.deviceId), root.service.online && root.service.connection.fresh, true)
        onChanged: ids => root.controller.edit("folderIds", ids)
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: "Use the share folder button to restore a folder."
    }
    SharedWidgetCaption {
        objectName: "sharing-change-summary"
        style: root.style
        Layout.fillWidth: true
        text: root.controller.noSharingChange ? "No shares selected for removal"
            : root.controller.removedShareIds.length + " shares will be removed; files are kept"
    }
    SharedWidgetTextButton {
        style: root.style
        objectName: "save-sharing"
        Layout.fillWidth: true
        text: "Save sharing"
        busyText: "Saving sharing"
        busy: root.controller.pending
        enabled: root.controller.service.online && !root.controller.blocked && !root.controller.targetMissing && !root.controller.noSharingChange
        onClicked: root.controller.save()
    }
    Component.onCompleted: Qt.callLater(choices.focusControl)
    Connections {
        target: root.controller
        function onFocusRequested(key) {
            if (key === "first-field")
                choices.focusControl();
        }
    }
}
