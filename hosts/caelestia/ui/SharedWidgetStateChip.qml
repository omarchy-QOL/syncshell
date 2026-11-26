import QtQuick
import Caelestia.Config
import "."

// The card's state as a chip of the same size, shape and type as the card's
// action button beside it, as in Dux; it explains the state on hover.
SharedWidgetTextButton {
    id: root
    property color colour
    fitCaption: true
    focusPolicy: Qt.NoFocus
    inactiveOnColour: colour
    // Omarchy's chip is its caption size, 5/6 of the body text, in bold. A bare
    // font.weight here would drop the inherited size for the default font.
    font: Tokens.font.body.builders.small.scale(0.833).weight(Font.Bold).build()
}
