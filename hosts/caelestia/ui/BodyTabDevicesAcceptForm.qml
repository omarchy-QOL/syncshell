pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components.controls
import "."
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var controller
    BodyFormHeader {
        Layout.fillWidth: true
        title: "Accept remote device request"
        busy: root.controller.busy
        onCancelled: root.controller.cancelForm()
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetCaption {
            text: "Name"
        }
        SharedWidgetFormField {
            Layout.fillWidth: true
            objectName: "syncshellInitialFocus"
            hint: "Optional name"
            text: root.controller.view.draft.deviceName || ""
            readOnly: root.controller.busy
            onTextEdited: root.controller.draft({
                deviceName: text
            })
        }
    }
    SharedWidgetInfoPair {
        Layout.fillWidth: true
        label: "Observed address"
        value: root.controller.view.draft.address || "unknown"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetInfoPair {
            Layout.fillWidth: true
            label: "Device ID"
            value: root.controller.view.draft.deviceId || ""
        }
        SharedWidgetIdCopyButton {
            value: root.controller.view.draft.deviceId || ""
            caption: ""
            help: "Copy device ID"
        }
    }
    SharedWidgetTextButton {
        Layout.fillWidth: true
        caption: "Accept remote device connection"
        primary: true
        busyCaption: "Accepting..."
        busy: root.controller.busy
        onClicked: root.controller.submitForm()
    }
}
