import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// One small card detail line: an optional icon, then text that elides.
RowLayout {
    id: root
    property string icon: ""
    property string text: ""
    property int elide: Text.ElideMiddle
    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall
    MaterialIcon {
        visible: root.icon !== ""
        text: root.icon
        color: Colours.palette.m3onSurfaceVariant
        fontStyle: Tokens.font.label.medium
    }
    StyledText {
        Layout.fillWidth: true
        text: root.text
        textFormat: Text.PlainText
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.label.medium
        elide: root.elide
    }
}
