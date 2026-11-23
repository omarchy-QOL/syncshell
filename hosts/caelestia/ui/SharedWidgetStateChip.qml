import QtQuick
import "."

// The card's state as a chip of the same size, shape and type as the card's
// action button beside it, as in Dux; it explains the state on hover.
SharedWidgetBusyButton {
    id: root
    property color colour
    fitCaption: true
    focusPolicy: Qt.NoFocus
    inactiveOnColour: colour
    font.weight: Font.Bold
}
