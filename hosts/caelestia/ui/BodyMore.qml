pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import "."
import "../models/PanelModel.js" as Model

// Omarchy's More: the Syncthing status word, errors per affected folder and
// the installation row. The footer's refresh rechecks errors, so there is no
// separate recheck button.
ColumnLayout {
    id: root
    required property var controller
    readonly property var service: controller.service
    readonly property var problemFolders: service.folders.filter(folder => Model.hasErrors(folder))
    readonly property string statusWord: problemFolders.length > 0 ? "errors" : controller.fresh ? "clean" : "unavailable"
    readonly property var installation: service.installation || ({})
    readonly property color dim: Colours.palette.m3onSurfaceVariant
    spacing: Tokens.spacing.small
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Syncthing status"
        }
        SharedWidgetCaption {
            text: root.statusWord
            // As large as its label, as in Omarchy; a bare font.weight would
            // fall back to the default font's size.
            font: Tokens.font.label.builders.medium.weight(Font.Bold).build()
            color: Model.statusColour(Colours.palette, root.statusWord === "errors" ? "error" : root.statusWord === "clean" ? "success" : "")
        }
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        visible: !root.controller.fresh
        text: root.problemFolders.length > 0 ? "Last reported errors; current status is unavailable." : "Current Syncthing status is unavailable."
        wrapMode: Text.Wrap
    }
    Repeater {
        model: root.problemFolders
        ColumnLayout {
            id: problem
            required property var modelData
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall
                MaterialIcon {
                    text: "folder"
                    color: root.dim
                    fontStyle: Tokens.font.label.medium
                }
                SharedWidgetCaption {
                    Layout.fillWidth: true
                    text: "affected: " + (problem.modelData.path || problem.modelData.id)
                    elide: Text.ElideLeft
                }
            }
            SharedWidgetCaption {
                Layout.fillWidth: true
                text: Model.errorDetails(problem.modelData)
                color: Model.statusColour(Colours.palette, "error")
                wrapMode: Text.Wrap
            }
        }
    }
    StyledRect {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Colours.palette.m3outlineVariant
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        SharedWidgetCaption {
            text: "Installation"
        }
        MaterialIcon {
            text: "info"
            color: Model.statusColour(Colours.palette, root.installation.available ? "success" : "warning")
            fontStyle: Tokens.font.label.large
            SharedWidgetToolTip {
                visible: infoHover.hovered
                text: root.installation.available ? "Existing installation found: executable" : "Syncthing executable not found"
            }
            HoverHandler {
                id: infoHover
            }
        }
        SharedWidgetCaption {
            Layout.fillWidth: true
            text: root.installation.executablePath || "—"
            color: Colours.palette.m3onSurface
            elide: Text.ElideMiddle
        }
        SharedWidgetIconButton {
            icon: "help"
            help: "Open Syncthing installation\nand removal documentation"
            onClicked: Qt.openUrlExternally("https://docs.syncthing.net/intro/getting-started.html")
        }
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        visible: !root.installation.available
        text: "Install Syncthing with your distribution's package manager, then refresh."
        color: Model.statusColour(Colours.palette, "warning")
        wrapMode: Text.Wrap
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: root.service.lifecycle.error || ""
        visible: text !== ""
        color: Model.statusColour(Colours.palette, "warning")
        wrapMode: Text.Wrap
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        text: "Some entries are omitted by the core's display limits. Open Web UI for the full list."
        visible: Object.values(root.service.truncation).some(n => n > 0)
        wrapMode: Text.Wrap
    }
}
