import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// Form text input at the panel's control size, so every side form's fields
// match; its caption stays a separate SharedWidgetCaption.
DTextField {
    implicitHeight: UiConstants.CONTROL_HEIGHT + 4
    topPadding: 2
    bottomPadding: 2
    font.pixelSize: Theme.fontSizeSmall
}
