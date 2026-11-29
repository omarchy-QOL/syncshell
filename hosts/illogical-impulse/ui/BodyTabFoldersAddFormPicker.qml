import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel

// Omarchy's directory picker inside the form: a location, its subdirectories,
// the parent, and "Use this directory".
ColumnLayout {
    id: root
    required property var style
    required property var controller
    spacing: style.spacing
    function go(path) {
        var clean = String(path || "").replace(/\/+$/, "") || "/";
        root.controller.browseLocation = clean;
    }
    BodyFormHeader {
        style: root.style
        Layout.fillWidth: true
        title: "Choose directory"
        onCanceled: root.controller.browsing = false
    }
    RowLayout {
        Layout.fillWidth: true
        SharedWidgetFormField {
            id: location
            objectName: "picker-location"
            style: root.style
            Layout.fillWidth: true
            label: "Location"
            text: root.controller.browseLocation
            onAccepted: root.go(item.text)
        }
        SharedWidgetTextButton {
            objectName: "picker-go"
            Layout.alignment: Qt.AlignBottom
            style: root.style
            text: "Go"
            onClicked: root.go(location.item.text)
        }
    }
    // The choice stays put above a list of any length.
    SharedWidgetTextButton {
        objectName: "picker-use"
        Layout.fillWidth: true
        style: root.style
        text: "Use this directory"
        onClicked: root.controller.useBrowsed()
    }
    SharedWidgetTextButton {
        objectName: "picker-parent"
        Layout.fillWidth: true
        style: root.style
        leftAlign: true
        text: "Parent directory"
        enabled: root.controller.browseLocation !== "/"
        onClicked: root.go(root.controller.browseLocation.replace(/\/[^\/]*$/, "") || "/")
    }
    FolderListModel {
        id: folders
        folder: "file://" + root.controller.browseLocation.split("/").map(encodeURIComponent).join("/")
        showFiles: false
        showHidden: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }
    Repeater {
        model: folders
        SharedWidgetTextButton {
            required property string fileName
            Layout.fillWidth: true
            style: root.style
            leftAlign: true
            text: fileName
            onClicked: root.go(root.controller.browseLocation.replace(/\/$/, "") + "/" + fileName)
        }
    }
    SharedWidgetCaption {
        style: root.style
        Layout.fillWidth: true
        visible: folders.status === FolderListModel.Ready && folders.count === 0
        text: "No subdirectories"
    }
    Component.onCompleted: Qt.callLater(location.focusControl)
}
