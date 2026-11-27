import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "../models/PanelModel.js" as Model
import "UiConstants.js" as UiConstants

// Omarchy's confirmation: confirm first, equal widths, the safe answer
// preselected. DConfirmDialogContent fixes Cancel first, so this composes
// the same DMS controls in Omarchy's order.
FocusScope {
    id: root
    property var controller: null
    readonly property var request: controller ? controller.confirmation : null
    readonly property var target: request ? request.target : ({})
    readonly property string action: request ? request.action : ""
    readonly property var text: Model.confirmText(action, target)
    // 0 confirms, 1 cancels.
    property int selectedButton: 1
    implicitHeight: content.implicitHeight
    focus: true
    function selectCancel() {
        selectedButton = 1;
        cancelButton.forceActiveFocus(Qt.TabFocusReason);
    }
    function activate(button) {
        if (!root.controller || root.controller.busy)
            return;
        if (button === 0)
            root.controller.confirm();
        else
            root.controller.cancelConfirmation();
    }
    Component.onCompleted: selectCancel()
    onRequestChanged: selectCancel()
    Keys.onPressed: event => {
        if (event.isAutoRepeat || controller.busy) {
            event.accepted = true;
            return;
        }
        switch (event.key) {
        case Qt.Key_Escape:
            controller.cancelConfirmation();
            break;
        case Qt.Key_Left:
        case Qt.Key_Right:
            selectedButton = event.key === Qt.Key_Left ? 0 : 1;
            (selectedButton === 0 ? confirmButton : cancelButton).forceActiveFocus(Qt.TabFocusReason);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            activate(selectedButton);
            break;
        default:
            return;
        }
        event.accepted = true;
    }
    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingL
        enabled: !root.controller || !root.controller.busy
        StyledText {
            width: parent.width
            text: root.text.title
            textFormat: root.text.styled ? Text.StyledText : Text.PlainText
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
            color: Theme.onSurface
            wrapMode: Text.Wrap
        }
        StyledText {
            width: parent.width
            text: root.text.message
            textFormat: Text.PlainText
            color: Theme.onSurfaceVariant
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        // Omarchy's answers: control height, one width for both, centered.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spacingS
            readonly property real answerWidth: Math.min((content.width - spacing) / 2,
                Math.max(96, Math.max(confirmMetrics.advanceWidth, cancelMetrics.advanceWidth) + Theme.spacingL * 2))
            TextMetrics {
                id: confirmMetrics
                text: root.text.confirm
                font.pixelSize: Theme.fontSizeMedium
            }
            TextMetrics {
                id: cancelMetrics
                text: root.text.cancel
                font.pixelSize: Theme.fontSizeMedium
            }
            DButton {
                id: confirmButton
                width: parent.answerWidth
                maximumWidth: width
                buttonHeight: UiConstants.CONTROL_HEIGHT
                // A long answer wraps rather than losing its end.
                wrapText: true
                text: root.text.confirm
                // Red only for what cannot simply be undone; otherwise both answers are neutral.
                variant: "tonal"
                danger: root.text.destructive
                KeyNavigation.tab: cancelButton
                onActiveFocusChanged: if (activeFocus)
                    root.selectedButton = 0
                onClicked: root.activate(0)
            }
            DButton {
                id: cancelButton
                width: parent.answerWidth
                maximumWidth: width
                buttonHeight: UiConstants.CONTROL_HEIGHT
                wrapText: true
                text: root.text.cancel
                variant: "tonal"
                KeyNavigation.tab: confirmButton
                onActiveFocusChanged: if (activeFocus)
                    root.selectedButton = 1
                onClicked: root.activate(1)
            }
        }
    }
}
