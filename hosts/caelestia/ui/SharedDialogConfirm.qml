pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.containers
import qs.services
import "."
import "../models/PanelModel.js" as Model

QQC.Popup {
    id: root
    required property var controller
    // Popup items carry no screen; resolve tokens through the visual parent.
    readonly property Item tokens: parent
    modal: true
    focus: true
    // Omarchy's dim answers no; an answer already sent can no longer be taken back.
    closePolicy: root.controller.busy ? QQC.Popup.NoAutoClose : QQC.Popup.CloseOnPressOutside
    // Fitted to its widest part, the text or the answers, as Noctalia's and
    // Omarchy's: the space after the content matches the padding before it.
    width: Math.min(400, parent.width, Math.ceil(Math.max(titleText.implicitWidth, detailText.implicitWidth,
        errorText.visible ? errorText.implicitWidth : 0, answers.implicitWidth)) + leftPadding + rightPadding)
    height: Math.min(parent.height, contentColumn.implicitHeight + padding * 2)
    x: (parent.width - width) / 2
    y: Math.max(0, (parent.height - height) / 2)
    padding: tokens.Tokens.padding.large
    // Return focus to the control that asked for confirmation, not the tabs.
    property Item returnFocus: null
    onAboutToShow: returnFocus = parent?.Window.window?.activeFocusItem ?? null
    onOpened: cancel.forceActiveFocus()
    onClosed: {
        if (root.controller.view.confirmation)
            root.controller.cancelConfirmation();
        const target = returnFocus;
        returnFocus = null;
        if (target)
            Qt.callLater(() => {
                if (target.visible && target.enabled)
                    target.forceActiveFocus();
            });
    }
    background: StyledRect {
        color: Colours.palette.m3surfaceContainerHigh
        radius: root.tokens.Tokens.rounding.large
    }
    // Dim the panel behind, as Omarchy's and DMS's confirmations do.
    QQC.Overlay.modal: StyledRect {
        color: Qt.rgba(0, 0, 0, 0.45)
        radius: root.tokens.Tokens.rounding.large
    }
    contentItem: ColumnLayout {
        id: contentColumn
        spacing: root.tokens.Tokens.spacing.medium
        StyledText {
            id: titleText
            Layout.fillWidth: true
            text: root.controller.view.confirmation?.title || ""
            textFormat: root.controller.view.confirmation?.styled ? Text.StyledText : Text.PlainText
            font: root.tokens.Tokens.font.title.small
            wrapMode: Text.Wrap
        }
        StyledFlickable {
            id: detailsScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: details.implicitHeight
            contentWidth: width
            contentHeight: details.implicitHeight
            clip: true
            interactive: contentHeight > height
            QQC.ScrollBar.vertical: StyledScrollBar {
                flickable: detailsScroll
            }
            ColumnLayout {
                id: details
                width: parent.width
                StyledText {
                    id: detailText
                    Layout.fillWidth: true
                    text: root.controller.view.confirmation?.detail || ""
                    textFormat: Text.PlainText
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }
                StyledText {
                    id: errorText
                    Layout.fillWidth: true
                    text: root.controller.error
                    textFormat: Text.PlainText
                    visible: !!text
                    wrapMode: Text.Wrap
                    color: Model.statusColour(Colours.palette, "error")
                }
            }
        }
        // Omarchy's order: confirm first, focus on the cancel choice.
        RowLayout {
            id: answers
            SharedWidgetTextButton {
                id: confirmButton
                readonly property bool destructive: root.controller.view.confirmation?.destructive !== false
                // Compact answers sized to their words; only a destructive one is filled red.
                fitCaption: true
                caption: root.controller.view.confirmation?.confirm || "Yes"
                primary: destructive
                busy: root.controller.busy
                inactiveColour: destructive ? Colours.palette.m3error : cancel.inactiveColour
                inactiveOnColour: destructive ? Colours.palette.m3onError : cancel.inactiveOnColour
                onClicked: root.controller.acceptConfirmation()
            }
            SharedWidgetTextButton {
                id: cancel
                fitCaption: true
                caption: root.controller.view.confirmation?.cancel || "No"
                disabled: root.controller.busy
                onClicked: root.controller.cancelConfirmation()
            }
        }
        Keys.onEscapePressed: root.controller.cancelConfirmation()
        Keys.onLeftPressed: confirmButton.forceActiveFocus()
        Keys.onRightPressed: cancel.forceActiveFocus()
    }
    Connections {
        target: root.controller
        function onViewChanged() {
            if (root.controller.view.confirmation)
                root.open();
            else
                root.close();
        }
    }
    Component.onCompleted: if (controller.view.confirmation)
        open()
}
