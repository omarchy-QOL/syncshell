import QtQuick
import qs.Ui as Ui

// Not folded into SharedWidgetTextButton: that swaps in an inert copy when disabled.
Ui.Button {
    id: root

    property string helpText: ""

    tooltipText: ""

    HoverHandler {
        id: tooltipHover
    }

    SharedWidgetToolTip {
        visible: root.helpText !== "" && tooltipHover.hovered
        text: root.helpText
        tooltipBackground: root.tooltipBackground
        tooltipForeground: root.tooltipForeground
        tooltipBorder: root.tooltipBorder
        fontFamily: root.fontFamily
    }
}
