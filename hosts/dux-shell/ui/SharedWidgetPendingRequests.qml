import QtQuick
import QtQuick.Layouts
import qs.Common

// Omarchy's pending requests: a caption, one selector, accept and reject.
// Folder offers and device requests differ only in their rows and actions.
ColumnLayout {
    id: root
    property string title: ""
    // Each option needs a unique value; rows and options keep one order.
    property var rows: []
    property var options: []
    property bool enabled: true
    property string acceptHelp: ""
    property string rejectHelp: ""
    property string note: ""
    property var parentPopout: null
    property string selectedValue: ""
    readonly property int selectedIndex: Math.max(0, options.findIndex(option => option.value === selectedValue))
    readonly property var selected: rows.length ? rows[selectedIndex] : null
    signal accepted(var row, var source)
    signal rejected(var row, var source)

    Layout.fillWidth: true
    visible: rows.length > 0
    spacing: Theme.spacingXS
    SharedWidgetCaption {
        text: root.title
    }
    SharedWidgetToolbar {
        selector: SharedWidgetDropdown {
            Layout.fillWidth: true
            options: root.options
            value: root.selected ? root.options[root.selectedIndex].value : ""
            placeholder: "No pending requests"
            parentPopout: root.parentPopout
            onSelected: value => root.selectedValue = value
        }
        SharedWidgetSquareActionButton {
            iconName: "check"
            success: true
            help: root.acceptHelp
            enabled: !!root.selected && root.enabled
            onClicked: root.accepted(root.selected, this)
        }
        SharedWidgetSquareActionButton {
            iconName: "close"
            danger: true
            help: root.rejectHelp
            enabled: !!root.selected && root.enabled
            onClicked: root.rejected(root.selected, this)
        }
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        visible: root.note !== ""
        text: root.note
        color: Theme.warning
    }
}
