import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

RowLayout {
    property string label: ""
    property string value: ""
    property color valueColor: Theme.onSurface
    spacing: Theme.spacingS
    StyledText {
        text: label
        color: Theme.onSurfaceVariant
        font.pixelSize: Math.round(Theme.fontSizeSmall * UiConstants.BODY_SMALL_SCALE)
        textFormat: Text.PlainText
    }
    StyledText {
        text: value
        color: valueColor
        font.pixelSize: Math.round(Theme.fontSizeSmall * UiConstants.BODY_SMALL_SCALE)
        textFormat: Text.PlainText
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideMiddle
        wrapMode: Text.NoWrap
    }
}
