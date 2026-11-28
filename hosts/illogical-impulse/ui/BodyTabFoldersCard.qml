import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

// Omarchy's folder card: name, copy, state chip; activity, detail and path
// rows beside Rescan, or Forget once the folder is unlinked.
SharedWidgetCard {
    id: root
    required property var folder
    readonly property var service: controller.service
    readonly property bool fresh: service.online && service.connection.fresh
    readonly property bool rescanning: service.busy && service._actionName === "folder.rescan" && service._actionTargetId === folder.id
    readonly property bool paused: folder.paused === true
    readonly property bool errors: Model.hasErrors(folder)

    title: Model.folderName(folder)
    titleHelp: folder.path ? "Open " + folder.path : "Folder unavailable"
    titleEnabled: !!folder.path
    onTitleClicked: Qt.openUrlExternally("file://" + folder.path.split("/").map(encodeURIComponent).join("/"))
    idValue: folder.id
    stateText: Model.folderStatus(folder, fresh, service.currentActivity && service.currentActivity.folderId === folder.id, rescanning)
    stateRole: Model.folderStateRole(stateText)
    actionName: paused ? "folder-forget" : "folder-rescan"
    actionText: paused ? "Forget" : "Rescan"
    actionBusyText: paused ? "Forgetting" : "Rescanning"
    actionTone: paused ? "danger" : "foreground"
    actionHelp: !fresh ? "Refresh current status before changing this folder"
        : paused ? "Remove only this unlinked Syncthing configuration" : "Rescan this folder for local changes"
    actionBusy: rescanning || service.busy && service._actionName === "folder.forget" && service._actionTargetId === folder.id
    actionEnabled: fresh && !controller.blocked
    onActionClicked: source => {
        if (!paused) {
            service.rescanFolder(folder.id);
            return;
        }
        controller.rememberTrigger(source);
        controller.ask("folder.forget", {folderId: folder.id},
            "Forget folder: " + (folder.label || folder.id) + " (folder ID: " + folder.id + ")?",
            "This removes only its Syncthing configuration. The directory and data files will not be deleted. "
            + (folder.markerName === ".stfolder" ? "Syncthing will also attempt to remove its internal .stfolder marker. " : "")
            + "Rejoining the same remote folder requires this exact Folder ID.");
    }

    BodyTabFoldersCardActivity {
        Layout.fillWidth: true
        style: root.style
        service: root.service
        folderId: root.folder.id
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        SharedWidgetDetailLine {
            style: root.style
            text: Model.folderMeta(root.folder, root.fresh, root.service.localDeviceId, root.rescanning)
            tone: root.errors ? "danger" : "foreground"
            muted: !root.errors
            // An error shares the line with its pointer to More, so it is whole on hover.
            tooltip: root.errors ? text : ""
        }
        SharedWidgetTextButton {
            objectName: "folder-errors"
            visible: root.errors
            style: root.style
            text: '(see "More" below)'
            help: "Show folder errors"
            onClicked: root.controller.showDiagnostics(root.folder.id)
        }
    }
    SharedWidgetDetailLine {
        style: root.style
        text: root.folder.path || ""
        elide: Text.ElideLeft
        tooltip: text
    }
}
