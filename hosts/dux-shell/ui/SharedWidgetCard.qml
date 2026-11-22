import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// Omarchy's outlined card, one template for folders and devices: the head
// (icon and name button, ID copy, state), an optional line below it, spare
// height, then details beside one action. Cards only fill in the content.
StyledRect {
    id: root
    property string iconName: ""
    property string title: ""
    property string titleHelp: ""
    property bool titleEnabled: true
    property string idValue: ""
    property string idHelp: ""
    property string stateText: ""
    property color stateColor: Theme.onSurfaceVariant
    property alias below: belowSlot.data
    default property alias details: detailSlot.data
    property string actionIcon: ""
    property string actionText: ""
    property string actionBusyText: ""
    property string actionHelp: ""
    property bool actionBusy: false
    property bool actionEnabled: true
    // The template's height, not its content's: the most detail lines any card has.
    readonly property int detailLines: 3
    signal titleClicked
    signal idCopied
    signal actionClicked

    implicitHeight: content.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    color: Theme.cardSurface
    border.width: Theme.outlineWidth
    border.color: Theme.outlineVariant
    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Theme.spacingM
        spacing: Theme.spacingS
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingXS
            SharedWidgetTooltipButton {
                id: nameButton
                Layout.maximumWidth: content.width - copyButton.width - stateLabel.implicitWidth - Theme.spacingXS * 2 - Theme.spacingM
                leftAlign: true
                iconName: root.iconName
                fontSize: Theme.fontSizeMedium
                text: root.title
                help: root.titleHelp
                enabled: root.titleEnabled
                onClicked: root.titleClicked()
            }
            SharedWidgetIdCopyButton {
                id: copyButton
                controlHeight: nameButton.height
                caption: ""
                value: root.idValue
                helpText: root.idHelp
                onCopySucceeded: root.idCopied()
            }
            Item {
                Layout.fillWidth: true
            }
            SharedWidgetCaption {
                id: stateLabel
                text: root.stateText
                color: root.stateColor
                font.weight: Font.Bold
            }
        }
        // Omarchy keeps the activity line's room even when nothing syncs, so a
        // sync never resizes the card, and every card has the same height.
        ColumnLayout {
            id: belowSlot
            Layout.fillWidth: true
            Layout.minimumHeight: lineProbe.implicitHeight
            spacing: 0
            StyledText {
                id: lineProbe
                visible: false
                text: " "
            }
        }
        // Spare tab height stays inside the card, above the details, so both
        // tabs keep one panel height.
        Item {
            Layout.fillHeight: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingS
            // Room for the longest card's details (the device card's three lines),
            // so folder and device cards share one height.
            ColumnLayout {
                id: detailSlot
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingS
                Layout.minimumHeight: (Theme.fontSizeSmall + UiConstants.DETAIL_LINE_EXTRA) * root.detailLines + spacing * (root.detailLines - 1)
                Layout.alignment: Qt.AlignBottom
                spacing: 2
            }
            SharedWidgetBusyButton {
                Layout.alignment: Qt.AlignBottom
                controlHeight: UiConstants.SMALL_CONTROL_HEIGHT
                iconName: root.actionIcon
                text: root.actionText
                busyText: root.actionBusyText
                help: root.actionHelp
                busy: root.actionBusy
                enabled: root.actionEnabled
                onClicked: root.actionClicked()
            }
        }
    }
}
