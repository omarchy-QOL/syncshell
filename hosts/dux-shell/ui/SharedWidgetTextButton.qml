import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "UiConstants.js" as UiConstants

// Compact text button at Omarchy's control size. DButton fixes a 14 px label
// and a 32 px minimum, so this keeps DButton's tokens on a smaller control.
// Tonal by default; `primary` marks the emphasized action, `flat` drops the fill.
// While `busy` it shows `busyText` with a moving icon and ignores input; its
// width covers both captions, so the busy text never resizes it.
FocusScope {
    id: root
    property string text: ""
    property string iconName: ""
    property string help: ""
    property bool primary: false
    property bool flat: false
    property bool checked: false
    property bool leftAlign: false
    // The icon after the text, as in Omarchy's More/Less.
    property bool iconAfter: false
    property real controlHeight: UiConstants.CONTROL_HEIGHT
    // DMS's body text, as its own DButton: Omarchy's body role in Dux's sizes.
    property real fontSize: Theme.fontSizeMedium
    // Omarchy's placeholders look disabled but keep their tooltip.
    property bool canActivate: true
    property bool busy: false
    property string busyText: ""
    readonly property string caption: busy && busyText ? busyText : text
    readonly property string shownIcon: busy && !iconName ? "sync" : iconName
    readonly property color foreground: !enabled || !canActivate ? Theme.onSurface_38 : primary || checked ? Theme.onPrimary : Theme.onSurface
    signal clicked

    function activateKey(event) {
        if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].indexOf(event.key) < 0)
            return;
        event.accepted = true;
        if (!event.isAutoRepeat && enabled && canActivate && !busy)
            clicked();
    }
    activeFocusOnTab: enabled && canActivate
    readonly property real iconRoom: shownIcon !== "" || busyText ? fontSize + 4 + (text !== "" ? Theme.spacingXS : 0) : 0
    implicitWidth: iconRoom + (text !== "" ? Math.max(textMetrics.advanceWidth, busyMetrics.advanceWidth) + 1 : 0) + Theme.spacingM * 2
    implicitHeight: controlHeight
    Keys.onPressed: event => activateKey(event)
    TextMetrics {
        id: textMetrics
        text: root.text
        font.pixelSize: root.fontSize
    }
    TextMetrics {
        id: busyMetrics
        text: root.busyText
        font.pixelSize: root.fontSize
    }
    Accessible.role: Accessible.Button
    Accessible.name: help || text
    StyledRect {
        id: surface
        anchors.fill: parent
        radius: Theme.buttonRadius(width, height, root.controlHeight, stateLayer.pressed, !root.flat)
        color: (!root.enabled || !root.canActivate) && !root.flat ? Theme.onSurface_12 : root.primary || root.checked ? Theme.primary : root.flat ? "transparent" : Theme.chipSurface
        FocusRing {
            visible: root.activeFocus
        }
        Row {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            x: root.leftAlign ? Theme.spacingM : (parent.width - width) / 2
            layoutDirection: root.iconAfter ? Qt.RightToLeft : Qt.LeftToRight
            spacing: root.shownIcon !== "" && root.text !== "" ? Theme.spacingXS : 0
            DIcon {
                id: icon
                anchors.verticalCenter: parent.verticalCenter
                visible: root.shownIcon !== ""
                name: root.shownIcon
                size: root.fontSize + 4
                color: root.foreground
                // Omarchy keeps a busy icon moving: refresh spins, the heart pulses.
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 1000
                    loops: Animation.Infinite
                    running: root.busy && root.shownIcon !== "monitor_heart"
                    onRunningChanged: if (!running)
                        icon.rotation = 0
                }
                SequentialAnimation on opacity {
                    running: root.busy && root.shownIcon === "monitor_heart"
                    loops: Animation.Infinite
                    onRunningChanged: if (!running)
                        icon.opacity = 1
                    NumberAnimation {
                        from: 1
                        to: 0.35
                        duration: 500
                    }
                    NumberAnimation {
                        from: 0.35
                        to: 1
                        duration: 500
                    }
                }
            }
            // Width from the text and the room left, not from a layout's
            // cached hint, so swapped busy captions never stay cut.
            StyledText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                visible: root.text !== ""
                width: Math.min(implicitWidth, Math.max(0, surface.width - Theme.spacingS * 2 - root.iconRoom))
                // StyledText wraps by default; a label must elide on one line.
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                text: root.caption
                textFormat: Text.PlainText
                font.pixelSize: root.fontSize
                color: root.foreground
            }
        }
        StateLayer {
            id: stateLayer
            anchors.fill: parent
            disabled: !root.enabled || root.busy
            stateColor: root.canActivate ? root.foreground : "transparent"
            cursorShape: root.canActivate ? Qt.PointingHandCursor : Qt.ArrowCursor
            tooltipText: root.help || null
            // Single-line tooltips drop everything after a line break.
            tooltipMultiline: root.help.indexOf("\n") >= 0
            onClicked: if (root.canActivate && !root.busy)
                root.clicked()
        }
    }
}
