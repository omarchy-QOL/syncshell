import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

ColumnLayout {
    id: root
    required property var controller
    property var parentPopout: null
    function focusFirst() {
        pathField.forceActiveFocus();
    }
    spacing: Theme.spacingS
    BodyFormHeader {
        Layout.fillWidth: true
        title: "Add folder"
        enabled: !root.controller.submitting
        onCancelled: root.controller.closeForm()
    }
    // Omarchy's source list: a folder invitation or a new folder identity.
    SharedWidgetDropdown {
        readonly property var offers: root.controller.service ? root.controller.service.pendingFolderOffers().filter(offer => !offer.encrypted) : []
        Layout.fillWidth: true
        visible: offers.length > 0
        parentPopout: root.parentPopout
        placeholder: "Create a new folder identity"
        value: root.controller.draft.pendingDeviceId ? JSON.stringify([root.controller.draft.folderId, root.controller.draft.pendingDeviceId]) : ""
        options: [
            {
                value: "",
                label: "Create a new folder identity"
            }
        ].concat(offers.map(offer => ({
                    value: JSON.stringify([offer.folderId, offer.deviceId]),
                    label: offer.label,
                    description: "by " + root.controller.service.deviceName(offer.deviceId)
                })))
        enabled: !root.controller.busy
        onSelected: value => root.controller.chooseFolderOffer(value)
    }
    SharedWidgetCaption {
        readonly property int encrypted: root.controller.service ? root.controller.service.pendingFolderOffers().filter(offer => offer.encrypted).length : 0
        Layout.fillWidth: true
        visible: encrypted > 0
        text: encrypted + " encrypted folder offer" + (encrypted === 1 ? " requires" : "s require") + " the Syncthing Web UI."
    }
    SharedWidgetCaption {
        text: "Local directory"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            id: pathField
            Layout.fillWidth: true
            text: root.controller.draft.path || ""
            placeholderText: "/path/to/my/folder"
            enabled: !root.controller.busy
            onTextEdited: root.controller.setDraft("path", text)
        }
        SharedWidgetIconButton {
            iconName: "folder_open"
            help: "Browse for directory"
            enabled: !root.controller.busy
            onClicked: root.controller.directoryPickerRequested()
        }
    }
    SharedWidgetCaption {
        text: "Label"
    }
    SharedWidgetFormField {
        Layout.fillWidth: true
        text: root.controller.draft.label || ""
        placeholderText: "Derived from the directory name when empty"
        enabled: !root.controller.busy
        onTextEdited: root.controller.setDraft("label", text)
    }
    SharedWidgetCaption {
        text: "Folder ID"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            Layout.fillWidth: true
            text: root.controller.draft.folderId || ""
            enabled: !root.controller.busy && !root.controller.draft.pendingDeviceId
            onTextEdited: root.controller.setDraft("folderId", text)
            onAccepted: root.controller.submit()
        }
        SharedWidgetIconButton {
            iconName: "refresh"
            help: "Generate a new folder ID"
            enabled: !root.controller.busy && !root.controller.draft.pendingDeviceId
            onClicked: root.controller.suggestFolderId()
        }
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: "Reuse the exact ID to rejoin an existing remote folder. A new ID creates a different folder identity."
    }
    StyledText {
        text: "Share with devices"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.onSurfaceVariant
    }
    SharedWidgetMultiSelect {
        Layout.fillWidth: true
        placeholder: "Local only"
        parentPopout: root.parentPopout
        options: root.controller.shareableDeviceOptions
        selectedValues: root.controller.draft.ids || []
        enabled: !root.controller.busy
        onToggled: value => root.controller.toggleDraft(value)
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: (root.controller.draft.ids || []).length ? "Selected devices receive a share offer and may need to accept it." : "Local only: not shared with other devices."
    }
    SharedWidgetTextButton {
        Layout.fillWidth: true
        text: "Add folder"
        busyText: "Adding..."
        primary: true
        busy: root.controller.submitting
        enabled: !!root.controller.service && root.controller.service.online && !!root.controller.draft.path && !!root.controller.draft.folderId
        onClicked: root.controller.submit()
    }
}
