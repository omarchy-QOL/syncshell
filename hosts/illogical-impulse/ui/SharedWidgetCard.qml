import QtQuick
import QtQuick.Layouts

// Omarchy's outlined card, one template for folders and devices: the head
// (name button, ID copy, state chip), spare height, then three detail rows
// beside one action. Cards only fill in the content.
Rectangle {
    id: root
    required property var style
    required property var controller
    property string title: ""
    property string titleHelp: ""
    property bool titleEnabled: true
    property string idValue: ""
    property string idNotice: "ID copied"
    property string stateText: ""
    property string stateRole: "muted"
    default property alias details: detailSlot.data
    property string actionText: ""
    property string actionBusyText: ""
    property string actionHelp: ""
    property string actionTone: "foreground"
    property string actionName: ""
    property bool actionBusy: false
    property bool actionEnabled: true
    readonly property int detailLines: 3
    // The state chip and the action share the wider one's width, right edges
    // flush, so head and action line up on every card.
    readonly property real sideWidth: Math.max(stateLabel.implicitWidth + 24, action.implicitWidth)
    signal titleClicked(var source)
    signal actionClicked(var source)

    implicitHeight: content.implicitHeight + 24
    radius: style.radius
    color: style.cardSurface
    border.width: 1
    border.color: style.outline
    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            SharedWidgetTextButton {
                objectName: "card-title"
                Layout.maximumWidth: content.width - copy.width - root.sideWidth - 16
                style: root.style
                text: root.title
                help: root.titleHelp
                enabled: root.titleEnabled
                onClicked: source => root.titleClicked(source)
            }
            SharedWidgetIdCopyButton {
                id: copy
                style: root.style
                controller: root.controller
                value: root.idValue
                notice: root.idNotice
            }
            Item {
                Layout.fillWidth: true
            }
            Rectangle {
                objectName: "card-state"
                Layout.preferredWidth: root.sideWidth
                Layout.preferredHeight: root.style.smallControlHeight
                radius: height / 2
                color: root.style.chipSurface
                SharedWidgetNativeText {
                    id: stateLabel
                    anchors.centerIn: parent
                    style: root.style
                    text: root.stateText
                    tone: root.stateRole
                    size: "caption"
                    strong: true
                }
            }
        }
        // Spare tab height stays inside the card, above the details.
        Item {
            Layout.fillHeight: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            // Three detail rows in every card, empty ones as placeholders, so a
            // sync, an error or hover never resizes the card.
            ColumnLayout {
                id: detailSlot
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.minimumHeight: (root.style.fontSize("caption") + 6) * root.detailLines + spacing * (root.detailLines - 1)
                Layout.alignment: Qt.AlignBottom
                spacing: 2
            }
            SharedWidgetTextButton {
                id: action
                objectName: root.actionName
                Layout.alignment: Qt.AlignBottom
                Layout.preferredWidth: root.sideWidth
                style: root.style
                text: root.actionText
                busyText: root.actionBusyText
                busy: root.actionBusy
                help: root.actionHelp
                tone: root.actionTone
                enabled: root.actionEnabled
                onClicked: source => root.actionClicked(source)
            }
        }
    }
}
