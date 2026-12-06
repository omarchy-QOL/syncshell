import QtQuick
import QtQuick.Layouts

// Omarchy's forced choice when the saved preference and systemd disagree:
// the message, then both answers, the preferred one first.
ColumnLayout {
    id: root
    required property var style
    required property var controller
    readonly property var decision: controller.drift
    objectName: "drift-choice"
    visible: decision !== null
    spacing: root.style.spacing
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: root.decision ? root.decision.message : ""
    }
    Repeater {
        model: root.decision ? [root.decision.first, root.decision.second] : []
        SharedWidgetTextButton {
            required property var modelData
            required property int index
            objectName: "drift-" + modelData.side
            Layout.fillWidth: true
            style: root.style
            text: modelData.label
            enabled: !root.controller.blocked
            onClicked: root.controller.chooseDrift(modelData)
        }
    }
}
