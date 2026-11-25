import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A form field: its caption, then one text input; extra children (such as a
// BROWSE button) follow the input on its row.
Column {
    id: root

    property alias label: caption.text
    property alias field: input
    property alias text: input.text
    property alias placeholderText: input.placeholderText
    property alias fieldEnabled: input.enabled
    property color foreground: Commons.Color.foreground
    property color dim: Qt.darker(foreground, 1.5)
    property string fontFamily: Style.font.family
    default property alias accessories: inputRow.data

    signal textEdited
    signal accepted

    width: parent ? parent.width : implicitWidth
    spacing: Style.space(6)

    SharedWidgetCaption {
        id: caption
        color: root.dim
        fontFamily: root.fontFamily
        font.bold: true
    }

    RowLayout {
        id: inputRow
        width: parent.width
        spacing: Style.space(6)

        TextField {
            id: input
            Layout.fillWidth: true
            foreground: root.foreground
            onTextEdited: root.textEdited()
            onAccepted: root.accepted()
        }
    }
}
