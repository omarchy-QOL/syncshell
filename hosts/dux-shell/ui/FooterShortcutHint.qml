import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

// Keys in the warning color, as in the Omarchy footer.
Item {
    id: root

    readonly property var shortcuts: [["r", "escan"], ["w", "ebUI"], ["p", "ause/continue"], ["s", "ettings"]]

    Layout.alignment: Qt.AlignHCenter
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row

        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM

        Repeater {
            model: root.shortcuts

            Row {
                id: shortcut

                required property var modelData

                StyledText {
                    objectName: "shortcutKey"
                    text: "[" + shortcut.modelData[0] + "]"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.warning
                }

                StyledText {
                    text: shortcut.modelData[1]
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.onSurfaceVariant
                }
            }
        }
    }
}
