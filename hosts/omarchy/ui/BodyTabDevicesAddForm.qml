import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
    id: root

    property var controller
    property var syncthing
    property bool submitting: false
    property string sourceId: ""
    property string deviceId: ""
    property string deviceName: ""
    property color foreground: Commons.Color.foreground
    property color dim: Qt.darker(foreground, 1.5)
    property color urgent: Commons.Color.urgent
    required property color warning
    property string fontFamily: Style.font.family
    readonly property bool popupOpen: sourceSelector.popupOpen

    signal canceled
    signal submissionStarted(bool started)

    function reset() {
        sourceId = "";
        deviceId = "";
        deviceName = "";
    }

    function closePopups() {
        sourceSelector.close();
    }

    function validDeviceId(value) {
        var id = String(value || "").trim().toUpperCase();
        if (!/^[A-Z2-7]{7}(-[A-Z2-7]{7}){7}$/.test(id))
            return false;
        if (id === String(syncthing && syncthing.localDeviceId || ""))
            return false;
        var rows = controller.remoteDeviceRows();
        for (let i = 0; i < rows.length; i++) {
            if (String(rows[i].id || "") === id)
                return false;
        }
        return true;
    }

    onVisibleChanged: if (visible)
        reset()

    width: parent ? parent.width : implicitWidth
    implicitHeight: content.implicitHeight + Style.space(8)

    Column {
        id: content
        anchors.fill: parent
        anchors.margins: Style.space(8)
        anchors.topMargin: 0
        spacing: Style.space(6)

        BodyFormHeader {
            title: "ADD REMOTE DEVICE"
            foreground: root.foreground
            cancelColor: root.urgent
            fontFamily: root.fontFamily
            cancelEnabled: !root.submitting
            onCanceled: root.canceled()
        }

        SharedWidgetDropdown {
            id: sourceSelector
            width: parent.width
            label: "Device source"
            value: root.sourceId
            options: root.controller.nearbyDeviceOptions()
            foreground: root.foreground
            fontFamily: root.fontFamily
            onChanged: function (value) {
                root.sourceId = value;
                root.deviceId = value;
            }
        }

        SharedWidgetFormField {
            label: "Device ID"
            text: root.deviceId
            fieldEnabled: root.sourceId === ""
            placeholderText: "XXXXXXX-XXXXXXX-XXXXXXX-XXXXXXX-..."
            foreground: root.foreground
            dim: root.dim
            fontFamily: root.fontFamily
            onTextEdited: root.deviceId = text.toUpperCase()
        }

        SharedWidgetCaption {
            visible: root.controller.nearbyDeviceOptions().length === 1
            width: parent.width
            text: "  No nearby device found. Use the device ID."
            color: root.warning
            fontFamily: root.fontFamily
            wrapMode: Text.WordWrap
        }

        SharedWidgetFormField {
            label: "Remote Device Name"
            text: root.deviceName
            placeholderText: "Optional; adopted from the remote when empty"
            foreground: root.foreground
            dim: root.dim
            fontFamily: root.fontFamily
            onTextEdited: root.deviceName = text
        }

        Button {
            width: parent.width
            text: root.submitting ? "ADDING..." : "ADD REMOTE DEVICE"
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: root.validDeviceId(root.deviceId) && root.syncthing && !root.submitting && !root.syncthing.folderMutationBusy
            onClicked: root.submissionStarted(root.syncthing.addDevice(root.deviceId, root.deviceName))
        }
    }
}
