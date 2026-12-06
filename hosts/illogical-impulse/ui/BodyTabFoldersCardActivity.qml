import QtQuick

// Omarchy's activity line: "File syncing", dots that count to three and start
// over, then the file. The dots keep their width, so the file stays put.
// A stale activity is labelled as such and does not move.
Row {
    id: root
    objectName: "activity-" + folderId
    required property var style
    property var service
    property string folderId: ""
    readonly property bool fresh: service && service.online && service.connection.fresh
    readonly property var activity: service ? service.currentActivity || ({}) : ({})
    readonly property string detail: service && (!folderId || activity.folderId === folderId)
        ? String(activity.detail || "") : ""
    property int frame: 0
    readonly property string dots: ["", ".", "..", "..."][frame]
    readonly property string tone: !fresh ? "muted" : activity.action === "removing" ? "danger"
        : activity.action === "upload" ? "success" : "accent"
    readonly property string text: !detail ? "" : fresh ? "File syncing" + dots + " " + detail : "Last reported: " + detail
    // A placeholder line, as on Omarchy: a sync never resizes the card.
    opacity: detail !== "" ? 1 : 0
    spacing: 0

    SharedWidgetNativeText {
        style: root.style
        text: root.fresh ? "File syncing" : "Last reported:"
        tone: root.fresh ? "accent" : "muted"
    }
    Item {
        implicitWidth: root.fresh ? dotsProbe.implicitWidth : 0
        implicitHeight: dotsProbe.implicitHeight
        width: implicitWidth
        height: implicitHeight
        SharedWidgetNativeText {
            style: root.style
            text: root.fresh ? root.dots : ""
            tone: "accent"
        }
        SharedWidgetNativeText {
            id: dotsProbe
            style: root.style
            visible: false
            text: "..."
        }
    }
    SharedWidgetNativeText {
        style: root.style
        text: " " + root.detail
        tone: root.tone
    }
    Timer {
        interval: 500
        running: root.detail !== "" && root.fresh
        repeat: true
        onTriggered: root.frame = (root.frame + 1) % 4
    }
}
