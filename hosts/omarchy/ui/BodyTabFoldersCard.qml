import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

SharedWidgetCard {
    id: root

    property var folder: ({})
    property bool online: false
    property bool mutationBusy: false
    property bool rescanning: false
    property string meta: ""
    property bool activityActive: false
    property string activityDots: ""
    property string activityDetail: ""
    property string activityAction: ""
    property color urgent: Commons.Color.urgent
    required property color warning
    required property color success
    required property color syncColor

    readonly property bool problem: folder && folder.problem
    readonly property bool syncing: folder && folder.syncing
    readonly property bool canOpen: folder && String(folder.path || "") !== ""
    readonly property var keyboardRows: [[titleButton, copyIdButton], [errorHint, actionButton]]

    signal openRequested
    signal forgetRequested
    signal errorDetailsRequested(string folderId)
    signal rescanRequested

    titleIcon: ""
    title: String(folder.label || "Unnamed folder")
    titleHelp: canOpen ? "Open " + String(folder.path || "") : "Folder unavailable"
    titleEnabled: canOpen
    idValue: String(folder.id || "")
    idNotice: "Folder ID copied"
    idHelp: "Copy folder ID"
    stateLabel: "UNKNOWN"
    borderColor: rescanning ? warning : (problem ? urgent : (syncing ? foreground : dim))
    actionVisible: folder
    actionIcon: folder.paused ? "󰅙" : "󰑐"
    actionText: folder.paused ? "FORGET" : "RESCAN"
    actionBusyText: "RESCANNING"
    actionBusy: rescanning
    actionHelp: folder.paused ? "Remove only this unlinked Syncthing configuration" : "Rescan this folder for local changes"
    actionForeground: folder.paused ? urgent : foreground
    actionBusyForeground: warning
    actionEnabled: online && !mutationBusy
    onTitleClicked: root.openRequested()
    onActionClicked: {
        if (root.folder.paused)
            root.forgetRequested();
        else
            root.rescanRequested();
    }

    BodyTabFoldersCardActivity {
        width: parent.width
        active: root.activityActive
        dots: root.activityDots
        detail: root.activityDetail
        action: root.activityAction
        syncColor: root.syncColor
        removalColor: root.urgent
        uploadColor: root.success
        fontFamily: root.fontFamily
    }

    Row {
        width: parent.width
        spacing: root.problem ? Style.space(4) : 0

        SharedWidgetDetailLine {
            width: Math.max(0, parent.width - errorHint.width - parent.spacing)
            value: root.meta
            color: root.problem ? root.urgent : root.dim
            fontFamily: root.fontFamily
        }

        Button {
            id: errorHint
            visible: root.problem
            width: visible ? implicitWidth : 0
            text: '(see "More" below)'
            foreground: root.urgent
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            horizontalPadding: 0
            verticalPadding: 0
            hasCursor: root.keyboardCursor === errorHint
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(errorHint);
            }
            onClicked: root.errorDetailsRequested(root.folder.id)
        }
    }

    SharedWidgetDetailLine {
        visible: root.canOpen
        width: parent.width
        value: String(root.folder.path || "")
        color: root.dim
        fontFamily: root.fontFamily
        elide: Text.ElideLeft
    }
}
