pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "."
import "../models/PanelModel.js" as Model
import "../../../shared/Paths.js" as Paths

// Omarchy's outlined folder card on the shared template: the activity line,
// meta and path beside the folder action.
SharedWidgetCard {
    id: root
    required property var controller
    readonly property var folder: controller.folder
    icon: "folder"
    title: folder ? Model.label(folder) : "No folder selected"
    titleHelp: folder?.path ? "Open " + folder.path : "Folder unavailable"
    titleEnabled: !!folder?.path
    idValue: folder ? folder.id : ""
    idHelp: "Copy folder ID"
    stateCaption: folder ? controller.folderStatus(folder) : ""
    stateColour: Model.statusColour(Colours.palette, Model.folderStateRole(stateCaption))
    stateHelp: Model.stateHelp(stateCaption)
    onTitleClicked: Qt.openUrlExternally(Model.fileUrl(Paths.resolveFolderPath(folder.path, controller.service.homePath)))
    onIdCopied: controller.showNotice("Folder ID copied", 5000)
    // Omarchy's activity line: "File syncing", dots that count to three and
    // start over, then the file. The dots keep their width, so the file stays put.
    RowLayout {
        id: activityLabel
        readonly property var activity: root.controller.service ? root.controller.service.currentActivity || ({}) : ({})
        readonly property string detail: root.controller.folderActivity(root.folder) ? String(activity.detail || "") : ""
        property int frame: 0
        Layout.fillWidth: true
        // A placeholder line, as on Omarchy: a sync never resizes the card.
        opacity: detail !== "" ? 1 : 0
        spacing: 0
        StyledText {
            text: "File syncing"
            textFormat: Text.PlainText
            font: Tokens.font.label.medium
            color: Model.statusColour(Colours.palette, Model.activityRole(""))
        }
        Item {
            implicitWidth: dotsProbe.implicitWidth
            implicitHeight: dotsProbe.implicitHeight
            StyledText {
                text: ["", ".", "..", "..."][activityLabel.frame]
                textFormat: Text.PlainText
                font: Tokens.font.label.medium
                color: Model.statusColour(Colours.palette, Model.activityRole(""))
            }
            StyledText {
                id: dotsProbe
                visible: false
                text: "..."
                font: Tokens.font.label.medium
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: " " + activityLabel.detail
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            maximumLineCount: 1
            font: Tokens.font.label.medium
            color: Model.statusColour(Colours.palette, Model.activityRole(activityLabel.activity.action || ""))
        }
        Timer {
            interval: 500
            repeat: true
            running: activityLabel.detail !== ""
            onTriggered: activityLabel.frame = (activityLabel.frame + 1) % 4
        }
    }
    StyledText {
        Layout.fillWidth: true
        // Empty rows stay as placeholders, so the card never reflows.
        opacity: root.folder ? 1 : 0
        text: Model.folderMeta(root.folder, root.controller.fresh, root.controller.service.localDeviceId, root.controller.rescanning(root.folder))
        textFormat: Text.PlainText
        color: Model.hasErrors(root.folder) ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        font: Tokens.font.label.medium
        elide: Text.ElideRight
        // The whole error on hover, as in Dux, instead of a taller card.
        SharedWidgetToolTip {
            visible: metaHover.hovered && !!text
            text: Model.errorDetails(root.folder)
        }
        HoverHandler {
            id: metaHover
        }
    }
    StyledText {
        Layout.fillWidth: true
        text: root.folder?.path || " "
        textFormat: Text.PlainText
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.label.medium
        elide: Text.ElideLeft
    }
    action: SharedWidgetBusyButton {
        readonly property bool paused: !!root.folder?.paused
        icon: paused ? "delete" : "refresh"
        caption: paused ? "Forget" : "Rescan"
        fitCaption: true
        busyCaption: paused ? "Forgetting..." : "Rescanning..."
        busy: root.controller.rescanning(root.folder)
        help: !root.controller.fresh ? "Refresh current status before changing this folder" : paused ? "Remove only this unlinked Syncthing configuration" : "Rescan this folder for local changes"
        disabled: !root.folder || !root.controller.fresh || root.controller.busy
        onClicked: {
            if (!paused)
                root.controller.service.rescanFolder(root.folder.id);
            else
                root.controller.confirm("folder.forget", {
                    folderId: root.folder.id
                }, Model.folderPrompt("Forget", Model.label(root.folder), root.folder.id), "This removes only its Syncthing configuration. The directory and data files will not be deleted. " + (root.folder.markerName === ".stfolder" ? "Syncthing will also attempt to remove its internal .stfolder marker. " : "") + "Rejoining the same remote folder requires this exact Folder ID.", {
                    styled: true
                });
        }
    }
}
