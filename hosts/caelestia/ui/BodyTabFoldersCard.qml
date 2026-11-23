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

// Omarchy's outlined folder card: name and ID chip with the state on the
// right, then meta and path with the folder action beside them.
StyledRect {
    id: root
    required property var controller
    readonly property var folder: controller.folder
    implicitHeight: content.implicitHeight + Tokens.padding.large * 2
    radius: Tokens.rounding.medium
    color: Colours.tPalette.m3surfaceContainerLow
    border.width: 1
    border.color: Colours.palette.m3outlineVariant
    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall
            SharedWidgetBusyButton {
                id: nameButton
                maxCaptionWidth: content.width - copyButton.width - stateText.implicitWidth - iconLabel.implicitWidth - spacing - horizontalPadding * 2 - Tokens.spacing.medium * 2
                icon: "folder"
                caption: root.folder ? Model.label(root.folder) : "No folder selected"
                help: root.folder?.path ? "Open " + root.folder.path : "Folder unavailable"
                disabled: !root.folder?.path
                onClicked: Qt.openUrlExternally(Model.fileUrl(Paths.resolveFolderPath(root.folder.path, root.controller.service.homePath)))
            }
            SharedWidgetIdCopyButton {
                id: copyButton
                visible: !!root.folder
                value: root.folder ? root.folder.id : ""
                caption: ""
                help: "Copy folder ID"
                onCopySucceeded: root.controller.showNotice("Folder ID copied", 5000)
            }
            Item {
                Layout.fillWidth: true
            }
            StyledText {
                id: stateText
                text: root.folder ? root.controller.folderStatus(root.folder) : ""
                color: Model.statusColour(Colours.palette, Model.folderStateRole(text))
                font.weight: Font.Bold
                SharedWidgetToolTip {
                    visible: stateHover.hovered && !!stateText.text
                    text: Model.stateHelp(stateText.text)
                }
                HoverHandler {
                    id: stateHover
                }
            }
        }
        // Omarchy's activity line: "File syncing", dots that count to three and
        // start over, then the file. The dots keep their width, so the file stays put.
        RowLayout {
            id: activityLabel
            readonly property var activity: root.controller.service ? root.controller.service.currentActivity || ({}) : ({})
            readonly property string detail: root.controller.folderActivity(root.folder) ? String(activity.detail || "") : ""
            property int frame: 0
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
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
        // Spare height from the taller tab stays inside the card.
        Item {
            Layout.fillHeight: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                spacing: 2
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
            }
            SharedWidgetBusyButton {
                Layout.alignment: Qt.AlignBottom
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
    }
}
