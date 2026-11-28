import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var style
    required property var controller
    SharedWidgetToolbar {
        BodyTabFoldersSelector { style: root.style; controller: root.controller; Layout.fillWidth: true; visible: root.controller.service.folders.length > 0 }
        // Omarchy's empty tab: the empty-state line takes the selector's place.
        SharedWidgetNativeText {
            style: root.style
            Layout.fillWidth: true
            visible: root.controller.service.folders.length === 0
            text: root.controller.service.online ? "No folders configured." : "Folder status is unavailable."
        }
        SharedWidgetIconButton {
            objectName: "add-folder"
            style: root.style
            text: "Add folder"
            actionIcon: "add"
            help: "Add an existing directory or accept a folder invitation"
            enabled: root.controller.service.online && !root.controller.blocked
            onClicked: source => { root.controller.rememberTrigger(source); root.controller.addFolder(null); }
        }
        SharedWidgetIconButton {
            objectName: "share-folder"
            visible: root.controller.service.folders.length > 0
            style: root.style
            text: "Share folder"
            actionIcon: "share"
            help: "Share folder\n(other device)"
            enabled: root.controller.folder !== null && root.controller.service.online && !root.controller.blocked
            onClicked: source => { root.controller.rememberTrigger(source); root.controller.shareFolder(root.controller.folder); }
        }
        SharedWidgetIconButton {
            objectName: "folder-pause"
            visible: root.controller.service.folders.length > 0
            readonly property bool paused: root.controller.folder !== null && root.controller.folder.paused === true
            style: root.style
            text: paused ? "Link folder" : "Unlink folder"
            actionIcon: paused ? "link" : "close"
            tone: paused ? "success" : "danger"
            help: root.controller.folder ? (paused ? "Link folder" : "Unlink folder (locally)") : "Select a folder"
            enabled: root.controller.folder !== null && root.controller.service.online && !root.controller.blocked
            onClicked: source => {
                root.controller.rememberTrigger(source);
                var folder = root.controller.folder;
                root.controller.ask(folder.paused ? "folder.resume" : "folder.pause", {folderId: folder.id},
                    (folder.paused ? "Link" : "Unlink") + " folder: " + (folder.label || folder.id) + " (folder ID: " + folder.id + ")?",
                    folder.paused ? "Syncthing will resume synchronization for this folder." : "Syncthing will pause synchronization. Its configuration and local files remain.");
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        active: root.controller.folder !== null
        sourceComponent: BodyTabFoldersCard { style: root.style; controller: root.controller; folder: root.controller.folder }
    }
    // Omarchy's pending requests under the card.
    BodyPendingRequests {
        style: root.style
        controller: root.controller
        kind: "folders"
        Layout.fillWidth: true
    }
}
