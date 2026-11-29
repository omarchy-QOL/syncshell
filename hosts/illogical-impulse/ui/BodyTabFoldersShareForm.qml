import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var style
    required property var controller
    BodyFormHeader {
        style: root.style
        Layout.fillWidth: true
        readonly property var folder: root.controller.service.folder(root.controller.draft.folderId)
        title: "Share " + (folder ? Model.folderName(folder) : "folder")
        enabled: !root.controller.pending
        onCanceled: root.controller.discard()
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: root.controller.service.shareableDevices().length === 0
        text: "No remote devices available. Add a remote device below."
    }
    SharedWidgetNativeText {
        style: root.style
        text: "Share with devices"
    }
    SharedWidgetMultiSelect {
        id: choices
        enabled: !root.controller.blocked
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        selectorKey: "sharing"
        showSummary: false
        label: Model.selectionSummary(options, selectedIds, "Local only")
        selectedIds: root.controller.draft.deviceIds || []
        options: root.controller.service.shareableDevices().map(device => ({
                    id: device.id,
                    label: device.name || device.id,
                    description: device.id
                }))
        onChanged: ids => root.controller.edit("deviceIds", ids)
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: root.controller.service.shareableDevices().length > 0
        text: (root.controller.draft.deviceIds || []).length ? "Selected devices receive a share offer and may need to accept it."
            : "Local only: not shared with other devices."
    }
    SharedWidgetTextButton {
        style: root.style
        objectName: "save-sharing"
        Layout.fillWidth: true
        text: "Save sharing"
        busyText: "Saving sharing"
        busy: root.controller.pending
        enabled: root.controller.service.online && !root.controller.blocked && !root.controller.targetMissing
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
