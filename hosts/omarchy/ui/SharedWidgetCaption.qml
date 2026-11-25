import QtQuick
import qs.Commons
import qs.Commons as Commons

// Small supporting text: field captions, hints and warnings.
Text {
    property string fontFamily: Style.font.family

    textFormat: Text.PlainText
    color: Qt.darker(Commons.Color.foreground, 1.5)
    font.family: fontFamily
    font.pixelSize: Style.font.caption
}
