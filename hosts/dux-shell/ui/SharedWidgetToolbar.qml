import QtQuick
import QtQuick.Layouts
import "UiConstants.js" as UiConstants

// Omarchy's toolbar row: one selector, then square actions of one size. Every
// selector row uses it, so the gaps match everywhere.
RowLayout {
    id: root
    property alias selector: selectorSlot.data
    default property alias actions: actionSlot.data
    Layout.fillWidth: true
    spacing: UiConstants.SELECTOR_GAP
    RowLayout {
        id: selectorSlot
        Layout.fillWidth: true
        spacing: 0
    }
    Row {
        id: actionSlot
        spacing: UiConstants.ACTION_GAP
    }
}
