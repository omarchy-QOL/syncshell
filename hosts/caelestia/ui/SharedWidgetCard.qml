pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import "."

// Omarchy's outlined card, one template for folders and devices, as in Dux:
// the head (name button, ID copy, state chip), spare height, then three detail
// rows beside one action. Cards fill in only the content.
StyledRect {
    id: root
    property string icon: ""
    property string title: ""
    property string titleHelp: ""
    property bool titleEnabled: true
    property string idValue: ""
    property string idHelp: ""
    property string stateCaption: ""
    property color stateColour
    property string stateHelp: ""
    // The three detail rows; empty ones stay as placeholders.
    default property alias details: detailSlot.data
    property alias action: actionSlot.data
    // State chip and action share the wider one's current width, right edges
    // flush, without room reserved for texts they do not show.
    readonly property SharedWidgetTextButton actionItem: actionSlot.children.length > 0 ? actionSlot.children[0] as SharedWidgetTextButton : null
    readonly property real sideWidth: Math.max(stateChip.visible ? stateChip.fittedWidth : 0, actionItem?.fittedWidth ?? 0)
    signal titleClicked
    signal idCopied

    implicitHeight: content.implicitHeight + Tokens.padding.large * 2
    radius: Tokens.rounding.medium
    color: Colours.tPalette.m3surfaceContainerLow
    border.width: 1
    border.color: Colours.palette.m3outlineVariant
    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall
            SharedWidgetTextButton {
                id: nameButton
                maxCaptionWidth: content.width - copyButton.width - root.sideWidth - iconLabel.implicitWidth - spacing - horizontalPadding * 2 - Tokens.spacing.medium * 2
                icon: root.icon
                caption: root.title
                help: root.titleHelp
                disabled: !root.titleEnabled
                onClicked: root.titleClicked()
            }
            SharedWidgetIdCopyButton {
                id: copyButton
                visible: root.idValue !== ""
                value: root.idValue
                caption: ""
                help: root.idHelp
                onCopySucceeded: root.idCopied()
            }
            Item {
                Layout.fillWidth: true
            }
            // The size of the action below it, right edges flush; the action's
            // icon sets the height the chip's text alone would not.
            SharedWidgetStateChip {
                id: stateChip
                visible: !!caption
                Layout.preferredWidth: root.sideWidth
                Layout.preferredHeight: actionSlot.implicitHeight > 0 ? actionSlot.implicitHeight : -1
                caption: root.stateCaption
                colour: root.stateColour
                help: root.stateHelp
            }
        }
        // Spare height from the taller tab stays inside the card.
        Item {
            Layout.fillHeight: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            ColumnLayout {
                id: detailSlot
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                spacing: 2
            }
            Item {
                id: actionSlot
                Layout.alignment: Qt.AlignBottom
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
        }
    }
}
