import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var style
    required property var controller
    readonly property var service: controller.service
    readonly property bool accepting: !!controller.draft.pendingDeviceId
    spacing: style.spacing
    BodyFormHeader {
        style: root.style
        Layout.fillWidth: true
        title: root.accepting ? "Accept folder invitation" : "Add folder"
        enabled: !root.controller.pending
        onCanceled: root.controller.discard()
    }
    SharedWidgetDropdown {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        selectorKey: "folder-offer"
        label: root.accepting ? "Invitation: " + root.controller.draft.folderId : "Use a folder invitation"
        selectedId: root.accepting ? Model.offerKey({folderId: root.controller.draft.folderId, deviceId: root.controller.draft.pendingDeviceId}) : ""
        options: root.controller.offerRows
        visible: options.length > 0 || root.accepting
        enabled: !root.controller.blocked
        help: "Choose the exact folder and offering device. Encrypted offers require the Web UI."
        onChosen: id => root.controller.chooseFolderOffer(id)
    }
    SharedWidgetTextButton {
        style: root.style
        text: "Open Web UI for encrypted invitations"
        visible: root.controller.offerRows.some(row => row.offer.encrypted)
        enabled: root.service.online && !root.controller.blocked
        onClicked: root.service.openWebUi()
    }
    // Omarchy's fields: the directory with its browse button, the label, then
    // the folder ID with its regenerate button.
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            id: path
            objectName: "folder-path"
            style: root.style
            Layout.fillWidth: true
            label: "Local directory"
            placeholder: "/path/to/my/folder"
            text: root.controller.draft.path || ""
            readOnly: root.controller.pending
            onEdited: value => root.controller.edit("path", value)
            onAccepted: root.controller.save()
        }
        SharedWidgetIconButton {
            objectName: "browse-directory"
            Layout.alignment: Qt.AlignBottom
            style: root.style
            text: "Browse"
            actionIcon: "browse"
            help: "Browse for directory"
            enabled: !root.controller.blocked
            onClicked: root.controller.browseRequested()
        }
    }
    SharedWidgetFormField {
        objectName: "folder-label"
        style: root.style
        Layout.fillWidth: true
        label: "Label"
        placeholder: "Derived from the directory name when empty"
        text: root.controller.draft.label || ""
        readOnly: root.controller.pending
        onEdited: value => root.controller.edit("label", value)
        onAccepted: root.controller.save()
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            objectName: "folder-id"
            style: root.style
            Layout.fillWidth: true
            label: "Folder ID"
            text: root.controller.draft.folderId || ""
            readOnly: root.controller.pending || root.accepting
            onEdited: value => root.controller.edit("folderId", value)
            onAccepted: root.controller.save()
        }
        SharedWidgetIconButton {
            objectName: "new-folder-id"
            Layout.alignment: Qt.AlignBottom
            style: root.style
            text: "New ID"
            actionIcon: "refresh"
            help: "Generate a new folder ID"
            busy: root.controller.preparing
            busyText: "Preparing ID"
            enabled: root.service.online && !root.controller.blocked
            onClicked: root.controller.generateFolderId()
        }
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: root.accepting ? "This identity belongs to the selected request. A new ID leaves it."
            : "Reuse the exact ID to rejoin an existing remote folder. A new ID creates a different folder identity."
    }
    SharedWidgetNativeText {
        objectName: "folder-preparation-error"
        style: root.style
        Layout.fillWidth: true
        text: root.controller.preparationError
        visible: text !== ""
        tone: "danger"
    }
    SharedWidgetNativeText {
        style: root.style
        text: "Share with devices"
    }
    SharedWidgetMultiSelect {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        selectorKey: "add-sharing"
        showSummary: false
        label: Model.selectionSummary(options, selectedIds, "Local only")
        selectedIds: root.controller.draft.deviceIds || []
        options: root.service.shareableDevices().map(device => ({
            id: device.id, label: device.name || device.id, description: device.id
        }))
        enabled: !root.controller.blocked
        onChanged: ids => root.controller.edit("deviceIds", ids)
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: root.accepting ? "Keep the offering device selected to accept this invitation."
            : (root.controller.draft.deviceIds || []).length ? "Selected devices receive a share offer and may need to accept it."
            : "Local only: not shared with other devices."
    }
    SharedWidgetNativeText {
        objectName: "folder-validation"
        style: root.style
        Layout.fillWidth: true
        text: root.controller.validation
        visible: text !== ""
        tone: "warning"
    }
    SharedWidgetTextButton {
        objectName: "save-folder"
        style: root.style
        Layout.fillWidth: true
        text: root.accepting ? "Accept folder" : "Add folder"
        busy: root.controller.pending
        busyText: "Adding folder"
        enabled: !root.controller.validation && root.service.online && !root.controller.blocked
        onClicked: root.controller.save()
    }
    Connections {
        target: root.controller
        function onFocusRequested(key) {
            if (key === "first-field") path.focusControl();
        }
    }
    Component.onCompleted: Qt.callLater(path.focusControl)
}
