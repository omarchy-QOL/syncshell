import QtQuick

// One small card detail line: an optional icon, then text that elides.
SharedWidgetCaption {
    property string icon: ""
    property string value: ""

    text: icon !== "" ? icon + "  " + value : value
    elide: Text.ElideRight
}
