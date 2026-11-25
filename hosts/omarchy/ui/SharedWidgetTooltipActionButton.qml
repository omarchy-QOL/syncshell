import QtQuick
import qs.Ui as Ui

// Not folded into SharedWidgetIconButton: card ID copy keeps the shell's panel action look.
Ui.PanelActionButton {
    id: root

    property string helpText: ""

    tooltipText: ""

    HoverHandler {
        id: tooltipHover
    }

    SharedWidgetToolTip {
        visible: root.enabled && root.helpText !== "" && tooltipHover.hovered
        text: root.helpText
        fontFamily: root.fontFamily
    }
}
