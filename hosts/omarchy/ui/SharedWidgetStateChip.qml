import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The card's state chip, framed on its inner edges only to sit in the corner.
BorderSurface {
    id: root

    property string text: ""
    property color foreground: Commons.Color.foreground
    property string fontFamily: Style.font.family

    implicitWidth: stateText.implicitWidth + Style.space(10)
    width: implicitWidth
    color: "transparent"
    borderSpec: Border.withWidth(Border.controlSpec("normal", root.foreground, Commons.Color.accent), "0 0 1 1")
    radius: 0

    Text {
        id: stateText
        anchors.centerIn: parent
        text: root.text
        textFormat: Text.PlainText
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
    }
}
