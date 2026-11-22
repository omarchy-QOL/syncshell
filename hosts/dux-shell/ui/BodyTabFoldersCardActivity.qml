import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "../models/PanelModel.js" as Model

// Omarchy's activity line: "File syncing", dots that count to three and start
// over, then the file. The dots keep their width, so the file stays put.
RowLayout {
    id: root
    property var service: null
    property string folderId: ""
    property int frame: 0
    readonly property var activity: service ? service.currentActivity || ({}) : ({})
    readonly property string detail: service && service.online && service.connection.fresh && folderId
        && activity.folderId === folderId ? String(activity.detail || "") : ""
    readonly property string text: detail ? "File syncing" + ["", ".", "..", "..."][frame] + " " + detail : ""
    spacing: 0
    // Hidden by opacity: the card keeps the line's room either way.
    opacity: detail !== "" ? 1 : 0

    StyledText {
        text: "File syncing"
        textFormat: Text.PlainText
        color: Theme[Model.activityRole("")]
    }
    Item {
        implicitWidth: dotsProbe.implicitWidth
        implicitHeight: dotsProbe.implicitHeight
        StyledText {
            text: ["", ".", "..", "..."][root.frame]
            textFormat: Text.PlainText
            color: Theme[Model.activityRole("")]
        }
        StyledText {
            id: dotsProbe
            visible: false
            text: "..."
        }
    }
    StyledText {
        Layout.fillWidth: true
        text: " " + root.detail
        textFormat: Text.PlainText
        wrapMode: Text.NoWrap
        elide: Text.ElideMiddle
        color: Theme[Model.activityRole(root.activity.action || "")]
        SharedWidgetToolTip {
            anchors.fill: parent
            text: root.detail
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: root.detail !== ""
        onTriggered: root.frame = (root.frame + 1) % 4
    }
}
