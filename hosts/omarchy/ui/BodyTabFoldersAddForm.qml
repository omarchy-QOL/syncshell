import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
    id: root

    property var controller
    property var syncthing
    property bool folderPickerRunning: false
    property color foreground: Commons.Color.foreground
    property color dim: Qt.darker(foreground, 1.5)
    property color urgent: Commons.Color.urgent
    required property color warning
    property string fontFamily: Style.font.family
    property alias pathText: addPathField.text
    property alias labelText: addLabelField.text
    property alias idText: addIdField.text
    property alias selectedDeviceIds: devicePicker.values
    property alias pendingFolderValue: pendingFolderPicker.value

    function reset() {
        addPathField.text = "";
        addLabelField.text = "";
        addIdField.text = "";
        devicePicker.values = [];
        pendingFolderPicker.value = "";
        devicePicker.close();
    }

    function closePopups() {
        if (devicePicker.popupOpen)
            devicePicker.close();
    }

    function focusPath() {
        addPathField.field.forceActiveFocus();
    }

    width: parent ? parent.width : implicitWidth
    implicitHeight: addColumn.implicitHeight + Style.space(8)
    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Escape) {
            controller.closeAddFolder();
            event.accepted = true;
        }
    }

    Column {
        id: addColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(8)
        anchors.topMargin: 0
        spacing: Style.space(6)

        BodyFormHeader {
            title: "ADD FOLDER"
            foreground: root.foreground
            cancelColor: root.urgent
            fontFamily: root.fontFamily
            cancelEnabled: !root.syncthing || !root.syncthing.folderMutationBusy
            onCanceled: root.controller.closeAddFolder()
        }

        SharedWidgetDropdown {
            id: pendingFolderPicker
            visible: options.length > 1
            width: parent.width
            showLabel: false
            value: ""
            options: root.controller.pendingFolderOptions()
            foreground: root.foreground
            fontFamily: root.fontFamily
            onChanged: function (value) {
                pendingFolderPicker.value = value;
                root.controller.applyPendingFolder(value);
            }
        }

        SharedWidgetCaption {
            readonly property int encryptedCount: root.controller.encryptedPendingOfferCount()
            visible: encryptedCount > 0
            width: parent.width
            text: encryptedCount + " encrypted folder offer" + (encryptedCount === 1 ? " requires" : "s require") + " the Syncthing Web UI."
            color: root.warning
            fontFamily: root.fontFamily
            wrapMode: Text.WordWrap
        }

        SharedWidgetFormField {
            id: addPathField
            label: "Local directory"
            fieldEnabled: !root.syncthing || !root.syncthing.folderMutationBusy
            placeholderText: "/path/to/my/folder"
            foreground: root.foreground
            dim: root.dim
            fontFamily: root.fontFamily

            SharedWidgetTooltipButton {
                text: "BROWSE"
                Layout.preferredHeight: addPathField.field.implicitHeight
                helpText: "Choose an existing local directory"
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                enabled: (!root.syncthing || !root.syncthing.folderMutationBusy) && !root.folderPickerRunning
                onClicked: root.controller.browseForFolder()
            }
        }

        SharedWidgetFormField {
            id: addLabelField
            label: "Label"
            fieldEnabled: !root.syncthing || !root.syncthing.folderMutationBusy
            placeholderText: "Derived from the directory name when empty"
            foreground: root.foreground
            dim: root.dim
            fontFamily: root.fontFamily
            onTextEdited: root.controller.addLabelFromOffer = false
        }

        SharedWidgetFormField {
            id: addIdField
            label: "Folder ID"
            fieldEnabled: !root.syncthing || !root.syncthing.folderMutationBusy
            placeholderText: root.syncthing && root.syncthing.folderPreparationBusy ? "Generating..." : "Required folder identity"
            foreground: root.foreground
            dim: root.dim
            fontFamily: root.fontFamily
            onTextEdited: root.controller.addIdEdited = true
            onAccepted: root.controller.submitAddFolder()

            SharedWidgetTooltipButton {
                text: "NEW ID"
                Layout.preferredHeight: addIdField.field.implicitHeight
                helpText: "Generate a new Syncthing folder ID"
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                enabled: root.syncthing && !root.syncthing.folderPreparationBusy && !root.syncthing.folderMutationBusy
                onClicked: {
                    root.controller.addIdEdited = false;
                    addIdField.text = "";
                    pendingFolderPicker.value = "";
                    root.syncthing.requestFolderIdSuggestion();
                }
            }
        }

        SharedWidgetCaption {
            width: parent.width
            text: "Reuse the exact ID to rejoin an existing remote folder. " + "A new ID creates a different folder identity."
            color: root.dim
            fontFamily: root.fontFamily
            wrapMode: Text.WordWrap
        }

        SharedWidgetMultiSelect {
            id: devicePicker
            width: parent.width
            label: "Share with devices"
            values: []
            options: root.controller.deviceOptions()
            noSelectionText: "Local only"
            placeholderText: "Find a device..."
            foreground: root.foreground
            fontFamily: root.fontFamily
            onChanged: function (values) {
                devicePicker.values = values;
            }
        }

        SharedWidgetCaption {
            width: parent.width
            text: devicePicker.values.length === 0 ? "Local only: not shared with other devices." : "Selected devices receive a share offer and may need to accept it."
            color: devicePicker.values.length === 0 ? root.warning : root.dim
            fontFamily: root.fontFamily
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }

        SharedWidgetCaption {
            visible: root.syncthing && root.syncthing.folderPreparationError !== ""
            width: parent.width
            text: root.syncthing ? root.syncthing.folderPreparationError : ""
            color: root.urgent
            fontFamily: root.fontFamily
            wrapMode: Text.WordWrap
        }

        Button {
            width: parent.width
            text: root.syncthing && root.syncthing.folderMutationBusy && root.syncthing.folderMutationAction === "add" ? "ADDING..." : "ADD FOLDER"
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: root.syncthing && root.syncthing.online && !root.syncthing.folderMutationBusy && String(addPathField.text || "").trim() !== "" && String(addIdField.text || "").trim() !== ""
            onClicked: root.controller.submitAddFolder()
        }
    }
}
