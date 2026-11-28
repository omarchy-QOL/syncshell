import QtQuick

// Host-only: ii and Waffle each bring their own text type, chosen at runtime.
Item {
    id: root
    required property var style
    property string text: ""
    property bool muted: false
    property string tone: "foreground"
    // Omarchy's type roles: title, body, secondary, caption.
    property string size: "body"
    property bool strong: false
    property int elide: Text.ElideNone
    Accessible.name: text
    readonly property alias item: content.item
    Loader {
        id: content
        anchors.fill: parent
        sourceComponent: style.text
    }
    implicitWidth: item ? item.implicitWidth : 0
    implicitHeight: item ? item.implicitHeight : 0
    Binding {
        target: root.item
        property: "text"
        value: root.text
    }
    Binding {
        target: root.item
        property: "font.pixelSize"
        value: root.style.fontSize(root.size)
    }
    Binding {
        target: root.item
        property: "font.weight"
        value: root.strong ? Font.Bold : Font.Normal
    }
    Binding {
        target: root.item
        property: "elide"
        value: root.elide
        when: root.elide !== Text.ElideNone
    }
    Binding {
        target: root.item
        property: "wrapMode"
        value: Text.NoWrap
        when: root.elide !== Text.ElideNone
    }
    Binding {
        target: root.item
        property: "width"
        value: root.width
        when: root.elide !== Text.ElideNone
    }
    Binding {
        target: root.item
        property: "color"
        value: root.style.colorFor(root.muted ? "muted" : root.tone)
    }
}
