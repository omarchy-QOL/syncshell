import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "../models/PanelModel.js" as Model
import "UiConstants.js" as UiConstants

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
    // One card detail row: its height and size, whatever it shows.
    Layout.preferredHeight: Theme.fontSizeSmall + UiConstants.DETAIL_LINE_EXTRA
    // Hidden by opacity: the card keeps the line's room either way.
    opacity: detail !== "" ? 1 : 0

    StyledText {
        text: "File syncing"
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeSmall
        color: Theme[Model.activityRole("")]
    }
    Item {
        implicitWidth: dotsProbe.implicitWidth
        implicitHeight: dotsProbe.implicitHeight
        StyledText {
            text: ["", ".", "..", "..."][root.frame]
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme[Model.activityRole("")]
        }
        StyledText {
            id: dotsProbe
            visible: false
            text: "..."
            font.pixelSize: Theme.fontSizeSmall
        }
    }
    StyledText {
        Layout.fillWidth: true
        text: " " + root.detail
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeSmall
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
