import QtQuick
import QtQuick.Layouts
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var style
    required property var controller
    required property var folder
    readonly property var service: controller.service
    readonly property var displayStatus: Model.folderDisplay(folder, service.online && service.connection.fresh,
        service.busy && service._actionName === "folder.rescan" && service._actionTargetId === folder.id)
    readonly property var status: folder.status || ({})
    spacing: style.spacing
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: root.folder.label || Model.basename(root.folder.path)
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Status"
        value: root.displayStatus.label
        tone: root.displayStatus.role
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Path"
        value: root.folder.path
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Contents"
        value: (root.status.globalFiles || 0) + " files · " + Model.bytes(root.status.globalBytes)
    }
    SharedWidgetInfoPair {
        style: root.style
        Layout.fillWidth: true
        label: "Remaining"
        value: (root.status.needTotalItems || 0) + " items · " + Model.bytes(root.status.needBytes)
    }
    Loader {
        id: progress
        Layout.fillWidth: true
        // Placeholder rows keep their room, so a sync never resizes the card.
        opacity: root.status.needTotalItems > 0 && root.status.globalBytes > 0 ? 1 : 0
        sourceComponent: root.style.progress
        Binding {
            target: progress.item
            property: "value"
            value: Math.max(0, 1 - Number(root.status.needBytes || 0) / Math.max(1, Number(root.status.globalBytes || 1)))
        }
    }
    BodyTabFoldersCardActivity {
        style: root.style
        service: root.service
        folderId: root.folder.id
        Layout.fillWidth: true
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: root.displayStatus.help
        muted: true
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        // One line, not one row per device: the card keeps a fixed height.
        readonly property int remote: (root.folder.devices || []).filter(row => row.id !== root.service.localDeviceId).length
        text: remote ? "Shared with " + remote + " remote device" + (remote === 1 ? "" : "s") : "Local only: no remote devices selected"
        muted: true
    }
    SharedWidgetBusyButton {
        objectName: "folder-errors"
        style: root.style
        text: "Show affected paths and errors"
        // Placeholder rows keep their room; the list of errors opens from here.
        opacity: root.displayStatus.hasErrors ? 1 : 0
        enabled: root.displayStatus.hasErrors
        tone: "danger"
        onClicked: root.controller.showDiagnostics(root.folder.id)
    }
    Flow {
        Layout.fillWidth: true
        spacing: 4
        SharedWidgetBusyButton {
            style: root.style
            text: "Rescan"
            enabled: root.service.online && !root.folder.paused && !root.controller.blocked
            busy: root.service.busy && root.service._actionName === "folder.rescan" && root.service._actionTargetId === root.folder.id
            busyText: "Rescanning"
            onClicked: root.service.rescanFolder(root.folder.id)
        }
        SharedWidgetBusyButton {
            style: root.style
            text: "Open"
            onClicked: Qt.openUrlExternally("file://" + root.folder.path.split("/").map(encodeURIComponent).join("/"))
        }
        SharedWidgetIdCopyButton {
            controller: root.controller
            style: root.style
            value: root.folder.id
        }
        SharedWidgetBusyButton {
            style: root.style
            text: "Forget"
            enabled: root.folder.paused === true && root.service.online && !root.controller.blocked
            tone: "danger"
            help: "Pause this folder before forgetting it. Files are kept."
            onClicked: source => {
                root.controller.rememberTrigger(source);
                root.controller.ask("folder.forget", {
                    folderId: root.folder.id
                }, "Forget folder: " + (root.folder.label || root.folder.id) + " (folder ID: " + root.folder.id + ")?", "This removes only its Syncthing configuration. The directory and data files will not be deleted. " + (root.folder.markerName === ".stfolder" ? "Syncthing will also attempt to remove its internal .stfolder marker. " : "") + "Rejoining the same remote folder requires this exact Folder ID.");
            }
        }
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: root.status.error || " "
    }
    SharedWidgetBusyButton {
        style: root.style
        text: "Recheck errors"
        opacity: Model.folderGroup(root.folder, true) === "errors" ? 1 : 0
        enabled: Model.folderGroup(root.folder, true) === "errors" && root.service.online && !root.controller.blocked
        busy: root.service.busy && root.service._actionName === "folder.recheck-errors"
        busyText: "Rechecking errors"
        onClicked: root.service.recheckErrors()
    }
}
