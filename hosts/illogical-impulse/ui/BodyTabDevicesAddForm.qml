import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var style
    required property var controller
    property bool accepting: false
    spacing: style.spacing
    BodyFormHeader {
        style: root.style
        Layout.fillWidth: true
        title: root.accepting ? "Accept remote device request" : "Add remote device"
        enabled: !root.controller.pending
        onCanceled: root.controller.discard()
    }
    SharedWidgetNativeText {
        style: root.style
        visible: !root.accepting
        text: "Device source"
    }
    SharedWidgetDropdown {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        visible: !root.accepting
        selectorKey: "nearby"
        label: {
            var id = root.controller.draft.sourceId || "manual";
            var device = root.controller.service.nearbyDevices.find(row => row.id === id);
            return device ? device.id : "Custom device ID";
        }
        selectedId: root.controller.draft.sourceId || "manual"
        enabled: !root.controller.blocked
        options: [{id: "manual", label: "Custom device ID", description: "Copy the ID from the other device"}].concat(
            // Omarchy lists nearby devices by their ID; name and addresses follow.
            root.controller.service.nearbyDevices.map(device => ({id: device.id, label: device.id,
                description: [device.name || ""].concat(device.addresses || []).filter(part => part !== "").join(" · ")})))
        onChosen: id => root.controller.chooseDeviceSource(id)
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: !root.accepting && root.controller.service.nearbyDevices.length === 0
        text: "No nearby device found. Use the device ID."
    }
    SharedWidgetFormField {
        id: deviceId
        objectName: "device-id"
        style: root.style
        Layout.fillWidth: true
        visible: !root.accepting
        text: root.controller.draft.deviceId || ""
        label: "Device ID"
        placeholder: "XXXXXXX-XXXXXXX-XXXXXXX-XXXXXXX-..."
        readOnly: root.accepting || root.controller.pending
        help: root.accepting ? "This is the requesting device's fixed identity." : ""
        onEdited: value => root.controller.edit("deviceId", value)
        onAccepted: root.controller.save()
    }
    // Omarchy shows a request's fixed identity as a row with its copy glyph.
    RowLayout {
        Layout.fillWidth: true
        visible: root.accepting
        SharedWidgetInfoPair {
            style: root.style
            Layout.fillWidth: true
            label: "Device ID"
            value: root.controller.draft.deviceId || ""
        }
        SharedWidgetIdCopyButton {
            Layout.alignment: Qt.AlignTop
            controller: root.controller
            objectName: "copy-request-device-id"
            style: root.style
            value: root.controller.draft.deviceId || ""
            notice: "Device ID copied"
        }
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Observed address"
        value: root.controller.draft.address || "Not reported"
        visible: root.accepting
    }
    SharedWidgetFormField {
        id: deviceName
        objectName: "device-name"
        style: root.style
        Layout.fillWidth: true
        text: root.controller.draft.deviceName || ""
        label: "Remote device name"
        placeholder: "Optional; adopted from the remote when empty"
        readOnly: root.controller.pending
        onEdited: value => root.controller.edit("deviceName", value)
        onAccepted: root.controller.save()
    }
    SharedWidgetNativeText {
        objectName: "device-validation"
        style: root.style
        Layout.fillWidth: true
        text: root.controller.validation
        visible: text !== ""
        tone: "warning"
    }
    SharedWidgetTextButton {
        objectName: "save-device"
        style: root.style
        Layout.fillWidth: true
        text: root.accepting ? "Accept remote device connection" : "Add remote device"
        busy: root.controller.pending
        busyText: "Adding device"
        enabled: !root.controller.validation && root.controller.service.online && !root.controller.blocked
        onClicked: root.controller.save()
    }
    Component.onCompleted: Qt.callLater(root.accepting ? deviceName.focusControl : deviceId.focusControl)
    Connections {
        target: root.controller
        function onFocusRequested(key) { if (key === "first-field") (root.accepting ? deviceName : deviceId).focusControl(); }
    }
}
