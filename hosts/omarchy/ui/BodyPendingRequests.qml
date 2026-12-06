import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Pending folder offers or device requests: pick one, then accept or reject it.
Column {
    id: root

    property string title: ""
    property string value: ""
    property var options: []
    property string helpText: ""
    property string acceptHelp: ""
    property string rejectHelp: ""
    property bool actionsEnabled: true
    property color foreground: Commons.Color.foreground
    required property color success
    property color urgent: Commons.Color.urgent
    property string fontFamily: Style.font.family
    property Item keyboardCursor: null
    property alias selector: selectorControl
    property alias acceptButton: acceptControl
    property alias rejectButton: rejectControl
    readonly property bool popupOpen: selectorControl.popupOpen
    readonly property var keyboardRow: [selectorControl, acceptControl, rejectControl]

    signal actionHovered(Item action)
    signal selected(string value)
    signal accepted
    signal rejected

    function close() {
        selectorControl.close();
    }

    visible: options.length > 0
    width: parent ? parent.width : implicitWidth
    spacing: Style.space(6)

    PanelSectionHeader {
        text: root.title
        foreground: root.foreground
        fontFamily: root.fontFamily
    }

    SharedWidgetToolbar {
        SharedWidgetDropdown {
            id: selectorControl
            Layout.fillWidth: true
            Layout.preferredHeight: Style.spacing.controlHeight
            showLabel: false
            rowHeight: Style.spacing.controlHeight
            value: root.value
            options: root.options
            interactive: options.length > 1
            helpText: root.helpText
            foreground: root.foreground
            fontFamily: root.fontFamily
            hasCursor: root.keyboardCursor === selectorControl
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(selectorControl);
            }
            onChanged: function (value) {
                root.selected(value);
            }
        }

        SharedWidgetIconButton {
            id: acceptControl
            glyph: ""
            helpText: root.acceptHelp
            foreground: root.success
            fontFamily: root.fontFamily
            enabled: root.actionsEnabled
            hasCursor: root.keyboardCursor === acceptControl
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(acceptControl);
            }
            onClicked: root.accepted()
        }

        SharedWidgetIconButton {
            id: rejectControl
            glyph: ""
            helpText: root.rejectHelp
            foreground: root.urgent
            fontFamily: root.fontFamily
            enabled: root.actionsEnabled
            hasCursor: root.keyboardCursor === rejectControl
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(rejectControl);
            }
            onClicked: root.rejected()
        }
    }
}
