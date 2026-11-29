pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "."
import "../models/PanelModel.js" as Model
import "../../../shared/Paths.js" as Paths

// Caelestia opens settings as a form page, not as Omarchy's in-panel
// SettingsMenu; hence the different file name. Groups sit apart, fields within
// a group leave room for the floating label above each box.
ColumnLayout {
    id: root
    spacing: Tokens.spacing.largeIncreased
    required property var owner
    required property var controller
    property string error: ""
    readonly property var draft: controller.view.settingsDraft || ({})
    readonly property string themeHelp: "Caelestia theme follows your shell colours."
    function setValue(key, value) {
        var next = Object.assign({}, draft);
        next[key] = value;
        controller.update({
            settingsDraft: next
        });
    }
    BodyFormHeader {
        Layout.fillWidth: true
        title: "Syncshell settings"
        busy: root.controller.busy
        onCancelled: {
            root.controller.update({
                settingsDraft: null
            });
            root.controller.cancelForm();
        }
    }
    // Panel: the bar icon and the two short timings share one row.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Panel"
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                FieldCaption {
                    text: "Bar icon"
                }
                SharedWidgetDropdown {
                    Layout.fillWidth: true
                    options: [["themed", "Syncthing (themed)"], ["branded", "Syncthing (branded)"], ["sync", "Glyph: sync"], ["cloud_sync", "Glyph: cloud_sync"], ["folder", "Glyph: folder"]].map(([value, label]) => ({
                                value: value,
                                label: label
                            }))
                    value: root.draft.icon || "themed"
                    onChosen: value => root.setValue("icon", value)
                }
            }
            Field {
                Layout.preferredWidth: root.width / 5
                Layout.alignment: Qt.AlignBottom
                key: "probeSeconds"
                placeholderText: "Probe (s)"
                number: true
            }
            Field {
                Layout.preferredWidth: root.width / 5
                Layout.alignment: Qt.AlignBottom
                key: "refreshSeconds"
                placeholderText: "Refresh (s)"
                number: true
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium
        SharedWidgetCaption {
            text: "Connection"
        }
        Field {
            key: "configPath"
            placeholderText: "Syncthing configuration path"
        }
        Field {
            key: "endpoint"
            placeholderText: "Endpoint (optional)"
        }
        // Both optional and usually empty.
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            Field {
                key: "credentialFile"
                placeholderText: "Credential file (optional)"
            }
            Field {
                key: "tlsCertificate"
                placeholderText: "TLS certificate (optional)"
            }
        }
        Field {
            key: "expectedDeviceId"
            placeholderText: "Expected device ID (optional)"
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium
        SharedWidgetCaption {
            text: "Service"
        }
        Field {
            key: "lifecycleUnit"
            placeholderText: "Systemd user unit"
        }
        Field {
            key: "lifecycleConfig"
            placeholderText: "Service configuration path"
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                StyledText {
                    Layout.fillWidth: true
                    text: "Let Syncshell start and stop this service"
                    wrapMode: Text.Wrap
                }
                StyledSwitch {
                    checked: root.draft.lifecycleAuthorized === true
                    onToggled: root.setValue("lifecycleAuthorized", checked)
                }
            }
            SharedWidgetCaption {
                Layout.fillWidth: true
                text: "It checks first that the service runs this Syncthing."
                wrapMode: Text.Wrap
            }
        }
        // Save applies every field above, so it closes the field groups.
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            SharedWidgetTextButton {
                Layout.fillWidth: true
                primary: true
                caption: "Save settings"
                busy: root.controller.busy
                onClicked: {
                    root.error = root.owner.preferences.save(root.draft);
                    if (!root.error) {
                        root.owner.adapter.core.restart();
                        root.controller.update({
                            settingsDraft: null
                        });
                        root.controller.cancelForm();
                    }
                }
            }
            SharedWidgetTextButton {
                readonly property bool enabledNow: root.owner.adapter.lifecycle.unitFileState === "enabled"
                Layout.fillWidth: true
                caption: enabledNow ? "Disable autostart" : "Enable autostart"
                disabled: root.controller.busy || !root.owner.adapter.canControlService
                onClicked: root.controller.confirm(enabledNow ? "lifecycle.disable" : "lifecycle.enable", {}, (enabledNow ? "Disable service autostart" : "Enable service autostart") + "?", "Change startup for the verified user service.")
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: !!root.error
            text: root.error
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Syncthing Web UI"
        }
        // Choosing changes nothing until Apply; both explain the themed choice.
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            SharedWidgetDropdown {
                Layout.fillWidth: true
                help: root.themeHelp
                options: [
                    {
                        value: "default",
                        label: "Default Syncthing UI"
                    },
                    {
                        value: "modern",
                        label: "Modern UI"
                    },
                    {
                        value: "themed",
                        label: "Caelestia theme"
                    }
                ]
                value: root.draft.webUiStyle || "default"
                onChosen: value => root.setValue("webUiStyle", value)
            }
            SharedWidgetTextButton {
                caption: "Apply"
                help: root.themeHelp
                busy: root.controller.busy
                onClicked: root.owner.applyWebUi(root.draft.webUiStyle)
            }
        }
    }
    // Caelestia keeps these settings in its plugins file, beside other plugins'.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Settings file"
        }
        SharedWidgetTextButton {
            Layout.fillWidth: true
            caption: "Open settings file"
            help: "Edit icon and Web UI preferences in plugins.json"
            onClicked: Quickshell.execDetached(Paths.editorCommand((Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia/plugins.json"))
        }
    }
    // Resets Syncthing's Web UI and removes the installed themes: a step
    // before uninstalling, not a Web UI choice.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Before uninstalling"
        }
        SharedWidgetTextButton {
            Layout.fillWidth: true
            caption: "Restore Syncthing's default Web UI"
            help: "Removes the Web UI themes Syncshell added"
            busy: root.controller.busy
            onClicked: root.controller.confirm("webui.remove-profile", {}, "Restore Syncthing's default Web UI?", "Removes the Web UI themes Syncshell added. Do this before uninstalling the plugin.")
        }
    }
    // Text fields with their title floating in the border.
    component Field: StyledTextField {
        required property string key
        property bool number: false
        Layout.fillWidth: true
        text: String(root.draft[key] ?? "")
        readOnly: root.controller.busy
        onTextEdited: root.setValue(key, number ? Number(text) : text)
    }
    // A dropdown's title, in the floating labels' size and inset.
    component FieldCaption: StyledText {
        Layout.leftMargin: Tokens.padding.medium
        font: Tokens.font.label.small
        color: Colours.palette.m3onSurfaceVariant
    }
    Component.onCompleted: if (!controller.view.settingsDraft)
        controller.update({
            settingsDraft: Model.clone(owner.preferences.values())
        })
}
