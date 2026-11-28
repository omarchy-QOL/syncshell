import QtQuick
import QtQuick.Layouts

// Omarchy's footer hint: keys in the warning colour, the rest muted.
Item {
    id: root
    required property var style
    readonly property var shortcuts: [["r", "escan"], ["w", "ebUI"], ["p", "ause/continue"], ["s", "ettings"]]
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    Row {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12
        Repeater {
            model: root.shortcuts
            Row {
                id: shortcut
                required property var modelData
                SharedWidgetNativeText {
                    objectName: "shortcut-key"
                    style: root.style
                    text: "[" + shortcut.modelData[0] + "]"
                    tone: "warning"
                    size: "caption"
                    strong: true
                }
                SharedWidgetCaption {
                    style: root.style
                    text: shortcut.modelData[1]
                }
            }
        }
    }
}
