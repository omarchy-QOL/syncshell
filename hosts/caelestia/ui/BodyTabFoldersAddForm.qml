pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components.controls
import "."
import "../models/PanelModel.js" as Model

// Omarchy's add-folder fields: captions above, browse and new ID inline.
ColumnLayout {
    id: root
    required property var controller
    readonly property bool locked: root.controller.busy || !!root.controller.view.confirmation
    readonly property var deviceIds: root.controller.view.draft.deviceIds || []
    signal browseRequested
    BodyFormHeader {
        Layout.fillWidth: true
        title: "Add folder"
        busy: root.controller.busy
        onCancelled: root.controller.cancelForm()
    }
    // Omarchy's source list: a folder invitation or a new folder identity.
    SharedWidgetDropdown {
        readonly property var offers: root.controller.service.pendingFolderOffers().filter(offer => !offer.encrypted)
        Layout.fillWidth: true
        visible: offers.length > 0
        placeholder: "Create a new folder identity"
        options: [{
                value: "",
                label: "Create a new folder identity"
            }].concat(offers.map(offer => ({
                    value: JSON.stringify([offer.folderId, offer.deviceId]),
                    label: offer.label,
                    detail: "by " + root.controller.service.deviceName(offer.deviceId)
                })))
        value: root.controller.view.draft.pendingDeviceId ? JSON.stringify([root.controller.view.draft.folderId, root.controller.view.draft.pendingDeviceId]) : ""
        disabled: root.locked
        onChosen: id => root.controller.chooseFolderOffer(id)
    }
    SharedWidgetCaption {
        readonly property int encrypted: root.controller.service.pendingFolderOffers().filter(offer => offer.encrypted).length
        Layout.fillWidth: true
        visible: encrypted > 0
        wrapMode: Text.WordWrap
        text: encrypted + " encrypted folder offer" + (encrypted === 1 ? " requires" : "s require") + " the Syncthing Web UI."
    }
    SharedWidgetCaption {
        text: "Local directory"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            objectName: "syncshellInitialFocus"
            Layout.fillWidth: true
            hint: "/path/to/my/folder"
            text: root.controller.view.draft.path || ""
            readOnly: root.locked
            onTextEdited: root.controller.draft({
                path: text
            })
        }
        SharedWidgetIconButton {
            icon: "folder_open"
            help: "Choose an existing local directory"
            disabled: root.controller.busy
            onClicked: root.browseRequested()
        }
    }
    SharedWidgetCaption {
        text: "Label"
    }
    SharedWidgetFormField {
        Layout.fillWidth: true
        hint: "Derived from the directory name when empty"
        text: root.controller.view.draft.label || ""
        readOnly: root.locked
        onTextEdited: root.controller.draft({
            label: text
        })
    }
    SharedWidgetCaption {
        text: "Folder ID"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            Layout.fillWidth: true
            hint: root.controller.idSuggestionPending ? "Generating..." : "Required folder identity"
            text: root.controller.view.draft.folderId || ""
            readOnly: root.locked || !!root.controller.view.draft.pendingDeviceId
            onTextEdited: root.controller.draft({
                folderId: text
            })
            onAccepted: root.controller.submitForm()
        }
        SharedWidgetIconButton {
            icon: "refresh"
            help: "Generate a new Syncthing folder ID"
            disabled: root.locked || !!root.controller.view.draft.pendingDeviceId
            onClicked: root.controller.suggestFolderId()
        }
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: "Reuse the exact ID to rejoin an existing remote folder. A new ID creates a different folder identity."
        wrapMode: Text.Wrap
    }
    SharedWidgetCaption {
        text: "Share with devices"
    }
    SharedWidgetMultiSelect {
        Layout.fillWidth: true
        placeholder: "Local only"
        disabled: root.locked
        options: root.controller.service.shareableDevices().map(d => ({
                    value: d.id,
                    label: d.name || d.id,
                    detail: d.id
                }))
        selectedIds: root.deviceIds
        onToggled: id => root.controller.draft({
                deviceIds: Model.toggle(selectedIds, id)
            })
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: root.deviceIds.length ? "Selected devices receive a share offer and may need to accept it." : "Local only: not shared with other devices."
        wrapMode: Text.Wrap
    }
    SharedWidgetTextButton {
        Layout.fillWidth: true
        caption: "Add folder"
        primary: true
        busyCaption: "Adding..."
        busy: root.controller.busy
        onClicked: root.controller.submitForm()
    }
}
