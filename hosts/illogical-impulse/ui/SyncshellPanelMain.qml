import QtQuick
import QtQuick.Layouts

// The frame (SyncshellPanelPopup) shows either this main content or the side
// card in the same pane; Omarchy has no separate file for it.
ColumnLayout {
    id: root
    required property var host
    readonly property var style: host.style
    readonly property var controller: host.controller
    readonly property var service: host.service
    spacing: style.spacing
    Header {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
    }
    Loader {
        id: tabs
        Layout.fillWidth: true
        sourceComponent: root.style.tabs
        Binding {
            target: tabs.item
            property: "selectedTab"
            value: root.controller.tab
        }
        Binding {
            target: tabs.item
            property: "folderCount"
            value: (root.service.folders || []).length
        }
        Binding {
            target: tabs.item
            property: "deviceCount"
            value: root.service.remoteDevices().length
        }
        Connections {
            target: tabs.item
            function onChosen(value) {
                root.controller.tab = value;
            }
        }
    }
    BodyTabFolders {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        visible: root.controller.tab === "folders"
    }
    BodyTabDevices {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        visible: root.controller.tab === "devices"
    }
    BodyPendingRequests {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
    }
    SharedWidgetTextButton {
        style: root.style
        text: root.controller.more ? "Less" : "More"
        onClicked: root.controller.more = !root.controller.more
    }
    BodyMore {
        style: root.style
        controller: root.controller
        Layout.fillWidth: true
        visible: root.controller.more
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        objectName: "connection-error"
        tone: "danger"
        text: root.service.lastError
        visible: text !== ""
    }
    SharedWidgetNativeText {
        style: root.style
        Layout.fillWidth: true
        text: root.service.actionNotice
        visible: text !== ""
    }
    SharedWidgetTextButton {
        style: root.style
        text: root.controller.confirmation ? "Resume confirmation" : "Resume draft"
        visible: root.controller.confirmation !== null || root.controller.view !== "" && !root.controller.formVisible
        onClicked: root.controller.reopen()
    }
}
