import QtQuick
import qs.modules.common.widgets

SecondaryTabBar {
    id: root
    property string selectedTab: "folders"
    // Omarchy names each tab with its count.
    property int folderCount: 0
    property int deviceCount: 0
    signal chosen(string value)
    currentIndex: 0
    onSelectedTabChanged: currentIndex = selectedTab === "folders" ? 0 : 1
    onCurrentIndexChanged: if (currentIndex >= 0) chosen(currentIndex === 0 ? "folders" : "devices")
    Component.onCompleted: currentIndex = selectedTab === "folders" ? 0 : 1
    SecondaryTabButton {
        objectName: "tab-folders"
        readonly property bool navigationControl: true
        function focusControl() { forceActiveFocus(); }
        buttonText: "Folders (" + root.folderCount + ")"
        onClicked: chosen("folders")
    }
    SecondaryTabButton {
        objectName: "tab-devices"
        readonly property bool navigationControl: true
        function focusControl() { forceActiveFocus(); }
        buttonText: "Devices (" + root.deviceCount + ")"
        onClicked: chosen("devices")
    }
}
