import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// Omarchy's outlined card, one template for folders and devices: the head
// (icon and name button, ID copy, state), spare height, then three detail
// rows beside one action. Cards only fill in the content.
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
    default property alias details: detailSlot.data
    property string actionIcon: ""
    property string actionText: ""
    property string actionBusyText: ""
    property string actionHelp: ""
    property bool actionBusy: false
    property bool actionEnabled: true
    // The template's height, not its content's.
    readonly property int detailLines: 3
    // State chip and action share the wider one's current width, with its icon,
    // without room reserved for texts they do not show.
    readonly property real sideWidth: Math.max(stateMetrics.advanceWidth, actionMetrics.advanceWidth + Theme.fontSizeSmall + 4 + Theme.spacingXS) + Theme.spacingM * 2
    TextMetrics {
        id: stateMetrics
        text: root.stateText
        font.pixelSize: Math.round(Theme.fontSizeSmall * UiConstants.CAPTION_SCALE)
        font.weight: Font.Bold
    }
    TextMetrics {
        id: actionMetrics
        text: root.actionBusy ? root.actionBusyText : root.actionText
        font.pixelSize: Theme.fontSizeSmall
    }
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
            SharedWidgetTextButton {
                id: nameButton
                Layout.maximumWidth: content.width - copyButton.width - root.sideWidth - Theme.spacingXS * 2 - Theme.spacingM
                leftAlign: true
                iconName: root.iconName
                fontSize: Theme.fontSizeSmall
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
            // The state reads as a chip the size of the action below it, right
            // edges flush, so head and action line up on every card.
            StyledRect {
                id: stateLabel
                Layout.preferredWidth: root.sideWidth
                Layout.preferredHeight: UiConstants.SMALL_CONTROL_HEIGHT
                radius: Theme.fullRadius(width, height)
                color: Theme.chipSurface
                StyledText {
                    anchors.centerIn: parent
                    text: root.stateText
                    textFormat: Text.PlainText
                    color: root.stateColor
                    font.pixelSize: Math.round(Theme.fontSizeSmall * UiConstants.CAPTION_SCALE)
                    font.weight: Font.Bold
                }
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
            // Three detail rows in every card, empty ones as placeholders (the
            // folder card's first row is its activity line), so all cards share
            // one height and a sync resizes nothing.
            ColumnLayout {
                id: detailSlot
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingS
                Layout.minimumHeight: (Math.round(Theme.fontSizeSmall * UiConstants.CAPTION_SCALE) + UiConstants.DETAIL_LINE_EXTRA) * root.detailLines + spacing * (root.detailLines - 1)
                Layout.alignment: Qt.AlignBottom
                spacing: 2
            }
            SharedWidgetTextButton {
                Layout.alignment: Qt.AlignBottom
                Layout.preferredWidth: root.sideWidth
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
