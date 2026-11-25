pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components.controls
import qs.services
import "."
import "../models/PanelModel.js" as Model

ColumnLayout {
    id: root
    required property var controller
    readonly property var options: root.controller.service.shareableDevices().map(d => ({
                value: d.id,
                label: d.name || d.id,
                detail: d.id
            }))
    BodyFormHeader {
        Layout.fillWidth: true
        title: "Share " + root.controller.service.folderLabel(root.controller.view.draft.folderId)
        busy: root.controller.busy
        onCancelled: root.controller.cancelForm()
    }
    SharedWidgetCaption {
        Layout.fillWidth: true
        visible: root.options.length === 0
        text: "No remote devices available. Add a remote device below."
        color: Model.statusColour(Colours.palette, "warning")
        wrapMode: Text.Wrap
    }
    SharedWidgetCaption {
        visible: root.options.length > 0
        text: "Share with devices"
    }
    SharedWidgetMultiSelect {
        Layout.fillWidth: true
        visible: root.options.length > 0
        placeholder: "Local only"
        disabled: root.controller.busy || !!root.controller.view.confirmation
        options: root.options
        selectedIds: root.controller.view.draft.deviceIds || []
        onToggled: id => root.controller.draft({
                deviceIds: Model.toggle(selectedIds, id)
            })
    }
    SharedWidgetTextButton {
        Layout.fillWidth: true
        visible: root.options.length > 0
        caption: "Save sharing"
        primary: true
        busyCaption: "Saving..."
        busy: root.controller.busy
        onClicked: root.controller.submitForm()
    }
}
