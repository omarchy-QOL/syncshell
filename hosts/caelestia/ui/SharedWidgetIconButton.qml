pragma ComponentBehavior: Bound

import QtQuick
import qs.components.controls
import qs.services
import "."
import "../models/PanelModel.js" as Model

IconButton {
    id: root
    property string help: ""
    // Omarchy tints removal red and linking or accepting green: the icon, not
    // the fill, so Remove and Reject do not shout beside their neighbours.
    property bool danger: false
    property bool success: false
    type: IconButton.Tonal
    inactiveColour: Colours.palette.m3secondaryContainer
    inactiveOnColour: danger ? Model.statusColour(Colours.palette, "error") : success ? Model.statusColour(Colours.palette, "success") : Colours.palette.m3onSecondaryContainer
    enabled: !disabled
    activeFocusOnTab: enabled
    border.width: activeFocus ? 2 : 0
    border.color: Colours.palette.m3primary
    SharedWidgetToolTip {
        // Only on hover, as in Omarchy: focus returning after a form would
        // cover the row above it.
        visible: root.hovered && !!root.help
        text: root.help
    }
    Accessible.name: help
    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            event.accepted = true;
            if (!event.isAutoRepeat && !disabled)
                clicked();
        }
    }
}
