import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import "../models/PanelModel.js" as Model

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
        spacing: Tokens.spacing.medium

        Repeater {
            model: root.shortcuts

            Row {
                id: shortcut

                required property var modelData

                StyledText {
                    objectName: "shortcutKey"
                    text: "[" + shortcut.modelData[0] + "]"
                    textFormat: Text.PlainText
                    // Omarchy's footer spacing.
                    font: Tokens.font.label.builders.small.letterSpacing(0.8).build()
                    color: Model.WARNING
                }

                StyledText {
                    text: shortcut.modelData[1]
                    textFormat: Text.PlainText
                    // Omarchy's footer spacing.
                    font: Tokens.font.label.builders.small.letterSpacing(0.8).build()
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
