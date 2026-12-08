import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../shared/Paths.js" as Paths

// Illogical opens settings as a side-card page, not as Omarchy's in-panel
// SettingsMenu; hence the different file name. Groups as on the Caelestia
// page: panel, Syncthing Web UI, service, then what to do before uninstalling.
ColumnLayout {
    id: root
    required property var host
    readonly property var style: host.style
    readonly property var settings: host.settings
    readonly property var controller: host.controller
    readonly property var service: host.service
    readonly property bool autostart: String(service.lifecycle.unitFileState || "").indexOf("enabled") === 0
    spacing: style.spacing
    enabled: !settings.saving
    Component.onCompleted: Qt.callLater(probe.focusControl)

    component GroupCaption: SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        Layout.topMargin: 8
        strong: true
    }

    BodyFormHeader {
        style: root.style
        title: "Syncshell settings"
        Layout.fillWidth: true
        onCanceled: root.settings.cancel()
    }

    GroupCaption {
        text: "PANEL"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetNativeText {
            style: root.style
            text: "Use branded icon"
            Layout.fillWidth: true
        }
        Loader {
            id: toggle
            objectName: "settings-branded-icon"
            readonly property bool navigationControl: true
            function focusControl() { if (item) item.forceActiveFocus(); }
            sourceComponent: root.style.toggle
            Binding {
                target: toggle.item
                property: "checked"
                value: root.settings.draft.monochrome === false
            }
            Connections {
                target: toggle.item
                function onToggled() {
                    root.settings.edit("monochrome", !toggle.item.checked);
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: root.style.spacing
        SharedWidgetFormField {
            id: probe
            style: root.style
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            objectName: "settings-probe"
            label: "Probe (s)"
            help: "1 to 3600"
            text: String(root.settings.draft.probeIntervalSeconds || "")
            onEdited: value => root.settings.edit("probeIntervalSeconds", value)
        }
        SharedWidgetFormField {
            style: root.style
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            objectName: "settings-refresh"
            label: "Refresh (s)"
            help: "60 to 3600"
            text: String(root.settings.draft.refreshIntervalSeconds || "")
            onEdited: value => root.settings.edit("refreshIntervalSeconds", value)
        }
    }

    GroupCaption {
        text: "SYNCTHING WEB UI"
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetDropdown {
            style: root.style
            controller: root.controller
            Layout.fillWidth: true
            selectorKey: "webui-profile"
            label: {
                var labels = {default: "Default Syncthing UI", modern: "Modern UI", themed: "Illogical theme"};
                return labels[root.settings.draft.webUi || "default"] || root.settings.draft.webUi;
            }
            help: "Illogical theme follows your shell colours."
            selectedId: root.settings.draft.webUi || "default"
            options: [
                {id: "default", label: "Default Syncthing UI"},
                {id: "modern", label: "Modern UI"},
                {id: "themed", label: "Illogical theme", help: "Follows your shell colours"}
            ]
            onChosen: id => root.settings.edit("webUi", id)
        }
        SharedWidgetTextButton {
            objectName: "reapply-profile"
            style: root.style
            text: "Apply"
            help: "Illogical theme follows your shell colours.\nApplies the selection again, even if another surface changed the shared theme."
            enabled: root.service.online && !root.controller.blocked
            onClicked: root.settings.save(root.style.palette, true)
        }
    }
    SharedWidgetInfoPair {
        objectName: "actual-webui-theme"
        style: root.style
        Layout.fillWidth: true
        label: "In use"
        value: {
            var theme = String(root.service.webUi.theme || "");
            return theme === "default" ? "Default Syncthing UI" : /-modern$/.test(theme) ? "Modern UI"
                : /-themed$/.test(theme) ? "Illogical theme" : theme || "Unknown";
        }
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: root.host.paletteController.error
        muted: false
        tone: "danger"
        visible: text !== ""
    }
    SharedWidgetTextButton {
        objectName: "retry-palette"
        style: root.style
        text: "Retry host colours"
        visible: root.host.paletteController.error !== ""
        enabled: root.host.paletteController.selected && root.service.online && !root.controller.blocked
        onClicked: root.host.paletteController.retry()
    }

    GroupCaption {
        text: "SERVICE"
        visible: root.service.canControlService === true
    }
    SharedWidgetTextButton {
        objectName: "autostart"
        style: root.style
        visible: root.service.canControlService === true
        text: root.autostart ? "Disable autostart" : "Enable autostart"
        help: "Start Syncthing on login; applies only to the verified syncthing.service user unit"
        enabled: !root.controller.blocked
        onClicked: source => {
            root.controller.rememberTrigger(source);
            root.controller.ask("lifecycle." + (root.autostart ? "disable" : "enable"), {}, "Change Syncthing service?",
                "This changes the authorized systemd user service for this Syncthing instance.");
        }
    }

    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: root.settings.error
        muted: false
        tone: "danger"
        visible: text !== ""
    }
    SharedWidgetTextButton {
        style: root.style
        objectName: "save-settings"
        Layout.fillWidth: true
        text: "Save settings"
        busy: root.settings.saving
        busyText: "Saving settings"
        onClicked: root.settings.save(root.style.palette)
    }

    GroupCaption {
        text: "SETTINGS FILE"
    }
    SharedWidgetTextButton {
        style: root.style
        objectName: "open-settings-file"
        Layout.fillWidth: true
        text: "Open settings file"
        help: "Edit icon and Web UI preferences in " + root.settings.path
        onClicked: Quickshell.execDetached(Paths.editorCommand(root.settings.path, JSON.stringify(root.settings.values, null, 2) + "\n"))
    }

    GroupCaption {
        text: "BEFORE UNINSTALLING"
    }
    SharedWidgetTextButton {
        style: root.style
        objectName: "cleanup-profiles"
        Layout.fillWidth: true
        text: "Restore Syncthing's default Web UI"
        help: "Removes the Web UI themes Syncshell added"
        enabled: root.service.online && !root.service.busy
        onClicked: source => {
            root.controller.rememberTrigger(source);
            root.controller.ask("webui.remove-profile", {}, "Clean up Syncshell Web UI profiles?", "Restore the default Syncthing Web UI, then remove only this adapter's owned profiles. Syncthing folders and configuration are kept.");
        }
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        text: "Then stop ii and run syncshell-ii remove, as the README describes."
    }
}
