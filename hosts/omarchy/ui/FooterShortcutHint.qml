import QtQuick
import qs.Commons

// Keys use the theme yellow, like other Omarchy plugin footers.
Row {
    id: root

    property var controller
    readonly property var shortcuts: [["r", "escan"], ["w", "ebUI"], ["p", "ause/continue"], ["s", "ettings"]]

    visible: !(root.controller.settingsMenuOpen || root.controller.settingsMigrationOpen)
    spacing: Style.space(12)

    Repeater {
        model: root.shortcuts

        Row {
            id: shortcut

            required property var modelData

            Text {
                objectName: "shortcutKey"
                text: "[" + shortcut.modelData[0] + "]"
                textFormat: Text.PlainText
                color: root.controller.warning
                font.family: root.controller.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 0.8
            }

            Text {
                text: shortcut.modelData[1]
                textFormat: Text.PlainText
                color: root.controller.dim
                font.family: root.controller.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 0.8
            }
        }
    }
}
