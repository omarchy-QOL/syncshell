import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// Omarchy's square icon action (add, share, link, accept, reject) at control
// size, with an optional busy spin; DIconButton starts at 40 px.
FocusScope {
    id: root
    property string iconName: ""
    property string help: ""
    property bool busy: false
    property bool danger: false
    // Accept actions, green like Omarchy's.
    property bool success: false
    property real size: UiConstants.CONTROL_HEIGHT
    property string tooltipSide: "bottom"
    signal clicked

    // DMS clamps tooltips to the popout surface, whose shadow margin runs past
    // the screen edge, so right-edge tooltips open to the left instead.
    function placeTooltip() {
        const surface = Window.window ? Window.window.contentItem : null;
        if (!surface)
            return;
        const centre = mapToItem(surface, width / 2, 0).x;
        const half = helpMetrics.advanceWidth / 2 + Theme.spacingM;
        tooltipSide = centre + half + Theme.spacingXL * 2 > surface.width ? "left" : "bottom";
    }

    activeFocusOnTab: enabled
    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.Button
    Accessible.name: help
    function activateKey(event) {
        if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].indexOf(event.key) < 0)
            return;
        event.accepted = true;
        if (!event.isAutoRepeat && enabled && !busy)
            clicked();
    }
    Keys.onPressed: event => activateKey(event)
    TextMetrics {
        id: helpMetrics
        font.pixelSize: Theme.fontSizeSmall
        font.family: Theme.fontFamily
        text: root.help
    }
    StyledRect {
        anchors.fill: parent
        radius: stateLayer.pressed ? Theme.buttonRadius(width, height, root.size, true, false) : Theme.fullRadius(width, height)
        color: root.enabled ? Theme.chipSurface : Theme.onSurface_12
        FocusRing {
            visible: root.activeFocus
        }
        DIcon {
            id: icon
            anchors.centerIn: parent
            name: root.busy ? "sync" : root.iconName
            size: Math.round(root.size * 0.6)
            color: !root.enabled ? Theme.onSurface_38 : root.danger ? Theme.error : root.success ? Theme.success : Theme.onSurfaceVariant
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 1000
                loops: Animation.Infinite
                running: root.busy
                onRunningChanged: if (!running)
                    icon.rotation = 0
            }
        }
        StateLayer {
            id: stateLayer
            anchors.fill: parent
            disabled: !root.enabled || root.busy
            tooltipText: root.help || null
            tooltipSide: root.tooltipSide
            tooltipMultiline: root.help.indexOf("\n") >= 0
            onContainsMouseChanged: if (containsMouse)
                root.placeTooltip()
            onClicked: root.clicked()
        }
    }
}
