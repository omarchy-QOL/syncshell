import QtQuick
import Quickshell

// Omarchy's copy glyph beside a name: the ID itself is the tooltip.
SharedWidgetIconButton {
    id: root
    required property var controller
    property string value: ""
    readonly property bool copied: value !== "" && controller.copiedId === value
    objectName: "copy-id-" + value
    actionIcon: copied ? "check" : "copy"
    text: copied ? "Copied" : "Copy ID"
    enabled: value !== ""
    help: value
    onClicked: {
        Quickshell.clipboardText = value;
        controller.recordCopy(value);
    }
}
