import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The card template shared by folder and device cards: a title button with ID
// copy, the state chip, the card's details, and one action in the corner.
BorderSurface {
    id: root

    property string titleIcon: ""
    property string title: ""
    property string titleHelp: ""
    property bool titleEnabled: true
    property string idValue: ""
    property string idNotice: ""
    property string idHelp: ""
    property string stateLabel: ""
    property color stateColor: foreground
    property color borderColor: dim
    property bool actionVisible: true
    property string actionIcon: ""
    property string actionText: ""
    property string actionBusyText: actionText
    property string actionHelp: ""
    property bool actionBusy: false
    property bool actionEnabled: true
    property color actionForeground: foreground
    property color actionBusyForeground: actionForeground
    property color foreground: Commons.Color.foreground
    property color dim: Qt.darker(foreground, 1.5)
    property string fontFamily: Style.font.family
    property var controller
    property Item keyboardCursor: null
    property alias titleButton: titleControl
    property alias copyIdButton: copyIdControl
    property alias actionButton: actionControl
    default property alias details: detailColumn.data

    signal actionHovered(Item action)
    signal titleClicked
    signal actionClicked

    implicitHeight: nameActions.implicitHeight + detailColumn.implicitHeight + Style.space(14)
    color: "transparent"
    borderSpec: Border.controlSpec("normal", borderColor, Commons.Color.accent)
    radius: Style.cornerRadius

    Row {
        id: nameActions
        z: 1
        anchors.left: parent.left
        anchors.top: parent.top
        spacing: Style.space(2)

        SharedWidgetTooltipButton {
            id: titleControl
            width: Math.min(implicitWidth, Math.max(Style.space(48), root.width - stateChip.width - copyIdControl.width - nameActions.spacing - Style.space(8)))
            clip: true
            iconText: root.titleIcon
            text: root.title
            helpText: root.titleHelp
            bordered: true
            leftAlign: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.body
            iconSize: Style.font.body
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            enabled: root.titleEnabled
            hasCursor: root.keyboardCursor === titleControl
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(titleControl);
            }
            onClicked: root.titleClicked()
        }

        SharedWidgetIdCopyButton {
            id: copyIdControl
            variant: "panel"
            size: titleControl.implicitHeight
            value: root.idValue
            notice: root.idNotice
            helpText: root.idHelp
            controller: root.controller
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            hasCursor: root.keyboardCursor === copyIdControl
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(copyIdControl);
            }
        }
    }

    SharedWidgetStateChip {
        id: stateChip
        z: 1
        anchors.right: parent.right
        anchors.top: parent.top
        height: nameActions.height
        text: root.stateLabel
        foreground: root.stateColor
        fontFamily: root.fontFamily
    }

    Column {
        id: detailColumn
        z: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: nameActions.bottom
        anchors.leftMargin: Style.space(8)
        anchors.rightMargin: actionControl.width + Style.space(14)
        anchors.topMargin: Style.space(6)
        spacing: Style.space(1)
    }

    SharedWidgetTextButton {
        id: actionControl
        z: 1
        visible: root.actionVisible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: implicitWidth
        height: titleControl.height
        iconText: root.actionIcon
        text: root.actionText
        busyText: root.actionBusyText
        busy: root.actionBusy
        tooltipText: root.actionHelp
        bordered: true
        foreground: root.actionForeground
        busyForeground: root.actionBusyForeground
        fontFamily: root.fontFamily
        fontSize: Style.font.body
        iconSize: Style.font.body
        horizontalPadding: Style.space(6)
        verticalPadding: Style.space(2)
        canActivate: root.actionEnabled
        hasCursor: root.keyboardCursor === actionControl
        onHovered: function (hovered) {
            if (hovered)
                root.actionHovered(actionControl);
        }
        onClicked: root.actionClicked()
    }
}
