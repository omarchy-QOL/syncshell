import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// One small line of card details: an optional icon, then text that elides.
RowLayout {
    id: root
    property string iconName: ""
    property string text: ""
    property color color: Theme.onSurfaceVariant
    property int elide: Text.ElideRight
    // Elided text keeps its whole value in a tooltip.
    property bool tooltip: false
    // Lines sharing a row, such as the rates, keep their natural width.
    property bool fill: true
    Layout.fillWidth: fill
    Layout.preferredHeight: Theme.fontSizeSmall + UiConstants.DETAIL_LINE_EXTRA
    spacing: Theme.spacingXS
    DIcon {
        visible: root.iconName !== ""
        name: root.iconName
        size: Theme.fontSizeSmall + 2
        color: root.color
    }
    StyledText {
        Layout.fillWidth: root.fill
        text: root.text
        textFormat: Text.PlainText
        color: root.color
        font.pixelSize: Math.round(Theme.fontSizeSmall * UiConstants.CAPTION_SCALE)
        wrapMode: Text.NoWrap
        elide: root.elide
        SharedWidgetToolTip {
            anchors.fill: parent
            visible: root.tooltip
            text: root.text
        }
    }
}
