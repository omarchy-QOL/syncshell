pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components.controls
import qs.services
import "."

// Tonal by default like the other shell controls; `primary` fills the main
// action. An optional icon leads the caption, as in Omarchy.
IconTextButton {
    id: root
    label.textFormat: Text.PlainText
    property bool primary: false
    type: primary ? TextButton.Filled : TextButton.Tonal
    iconLabel.visible: icon !== ""
    property bool busy: false
    property string caption: ""
    // Caps the caption width; longer captions end with an ellipsis.
    property real maxCaptionWidth: -1
    // Hugs the current caption instead of reserving room for the busy one.
    property bool fitCaption: false
    property string busyCaption: "Working..."
    property string help: ""
    property string feedback: ""
    property string copyValue: ""
    text: feedback || (busy ? busyCaption : maxCaptionWidth > 0 ? elideMetrics.elidedText : caption)
    // The width of what it shows now; cards size chip and action to the wider.
    readonly property real fittedWidth: (busy ? busyMetrics.advanceWidth : idleMetrics.advanceWidth) + (icon !== "" && !busy ? iconLabel.implicitWidth + spacing : 0) + horizontalPadding * 2
    implicitWidth: fitCaption ? fittedWidth : Math.max(maxCaptionWidth > 0 ? Math.min(idleMetrics.width, maxCaptionWidth) : idleMetrics.width, busyMetrics.width, feedbackMetrics.width) + (icon !== "" ? iconLabel.implicitWidth + spacing : 0) + horizontalPadding * 2
    // Omarchy keeps a busy button's icon moving: refresh spins, the others pulse.
    RotationAnimator {
        target: root.iconLabel
        from: 0
        to: 360
        duration: 1000
        loops: Animation.Infinite
        running: root.busy && root.icon === "refresh"
        onRunningChanged: if (!running)
            root.iconLabel.rotation = 0
    }
    SequentialAnimation {
        running: root.busy && root.icon !== "" && root.icon !== "refresh"
        loops: Animation.Infinite
        onRunningChanged: if (!running)
            root.iconLabel.opacity = 1
        OpacityAnimator {
            target: root.iconLabel
            from: 1
            to: 0.35
            duration: 500
        }
        OpacityAnimator {
            target: root.iconLabel
            from: 0.35
            to: 1
            duration: 500
        }
    }
    TextMetrics {
        id: elideMetrics
        font: root.font
        text: root.caption
        elide: Text.ElideRight
        elideWidth: root.maxCaptionWidth
    }
    TextMetrics {
        id: idleMetrics
        font: root.font
        text: root.caption
    }
    TextMetrics {
        id: busyMetrics
        font: root.font
        text: root.busyCaption
    }
    TextMetrics {
        id: feedbackMetrics
        font: root.font
        text: root.copyValue ? "Copied" : ""
    }
    SharedWidgetToolTip {
        // Only on hover, as in Omarchy: focus returning after a form would
        // cover the row above it.
        visible: hover.hovered && !!root.help
        text: root.help
    }
    HoverHandler {
        id: hover
        enabled: !!root.help
    }
    Timer {
        id: feedbackTimer
        interval: 2000
        onTriggered: root.feedback = ""
    }
    onCopyValueChanged: feedback = ""
    onClicked: if (copyValue) {
        Quickshell.clipboardText = copyValue;
        feedback = "Copied";
        feedbackTimer.restart();
    }
    disabled: busy
    enabled: !disabled && !busy
    activeFocusOnTab: enabled
    border.width: activeFocus ? 2 : 0
    border.color: Colours.palette.m3primary
    Connections {
        target: root
        function onClicked() {
            if (root.isToggle)
                Qt.callLater(() => root.internalChecked = root.checked);
        }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            event.accepted = true;
            if (!event.isAutoRepeat && !disabled && !busy)
                clicked();
        }
    }
    // Only when focus moves here: the host hands focus back after a pointer
    // enters the popout, and that must not scroll the form back to this button.
    onFocusChanged: if (focus)
        Qt.callLater(() => {
            if (activeFocus)
                ensureVisible();
        })
    function ensureVisible() {
        var ancestor = parent;
        while (ancestor) {
            let viewport = ancestor as Flickable;
            if (viewport) {
                let position = mapToItem(viewport.contentItem, 0, 0).y;
                viewport.contentY = Math.max(0, Math.min(position, Math.max(viewport.contentY, position + height - viewport.height), viewport.contentHeight - viewport.height));
                break;
            }
            ancestor = ancestor.parent;
        }
    }
}
