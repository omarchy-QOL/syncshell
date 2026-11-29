import QtQuick
import QtQuick.Layouts

// Omarchy's footer: launchers on one row, the panel-wide actions and settings
// on the next, both captions in Omarchy's words.
ColumnLayout {
    id: root
    required property var host
    readonly property var style: host.style
    readonly property var controller: host.controller
    readonly property var service: host.service
    spacing: root.style.spacing
    Loader {
        Layout.fillWidth: true
        active: root.service.busy || root.service.refreshing
        visible: active
        sourceComponent: root.style.busyIndicator
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: root.style.palette.border
    }
    Row {
        spacing: root.style.spacing
        SharedWidgetTextButton {
            style: root.style
            text: "Web UI"
            help: "Open the Syncthing Web UI"
            enabled: root.service.online && !root.controller.blocked
            onClicked: root.service.openWebUi()
        }
        Repeater {
            model: ["TUI", "GUI"]
            SharedWidgetTextButton {
                required property string modelData
                style: root.style
                text: modelData
                enabled: false
                disabledReason: "To be added soon."
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: root.style.spacing
        // Equal halves: busy captions must not starve the other label.
        SharedWidgetTextButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            style: root.style
            size: "secondary"
            text: "Rescan all folders"
            busyText: "Rescanning..."
            busy: root.service.busy && root.service._actionName === "folder.rescan-all"
            enabled: root.service.online && !root.controller.blocked && (root.service.folders || []).some(folder => !folder.paused)
            help: "Rescan all folders for local changes."
            onClicked: root.service.rescanAllFolders()
        }
        SharedWidgetTextButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            objectName: "refresh"
            style: root.style
            size: "secondary"
            text: "Refresh Sync.status"
            busyText: "Rechecking Syncthing"
            busy: root.service.refreshing || root.service.busy && root.service._actionName === "folder.recheck-errors"
            enabled: !root.controller.blocked
            help: "Request latest Syncthing state.\nActive folders with current errors\nrescanned and errors rechecked."
            onClicked: root.service.refreshStatus()
        }
        SharedWidgetIconButton {
            objectName: "settings"
            style: root.style
            text: "Settings"
            actionIcon: "settings"
            help: "Syncshell settings"
            onClicked: source => {
                root.controller.rememberTrigger(source);
                root.host.settings.begin();
            }
        }
    }
}
