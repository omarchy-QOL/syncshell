import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Column {
    id: root

    property var controller
    required property Item cardAnchor
    property var syncthing
    property color foreground: Commons.Color.foreground
    property color dim: Qt.darker(foreground, 1.5)
    property color urgent: Commons.Color.urgent
    required property color warning
    required property color success
    property string fontFamily: Style.font.family
    property Item keyboardCursor: null

    property string selectedDeviceId: ""
    property string selectedPendingId: ""
    property bool addOpen: false
    property bool acceptOpen: false
    property bool foldersOpen: false
    property bool submitting: false

    readonly property var remoteRows: controller.remoteDeviceRows()
    readonly property var pendingRows: controller.pendingDeviceRows()
    readonly property var selectedDevice: rowById(remoteRows, selectedDeviceId)
    readonly property var selectedPending: rowById(pendingRows, selectedPendingId)
    readonly property bool popupOpen: deviceSelector.popupOpen || pendingRequests.popupOpen || addForm.popupOpen || foldersForm.popupOpen
    readonly property var keyboardRows: {
        var rows = [[deviceSelector, addDeviceButton, deviceFoldersButton, removeDeviceButton]];
        if (deviceCard.visible)
            rows = rows.concat(deviceCard.keyboardRows);
        if (pendingRequests.visible)
            rows.push(pendingRequests.keyboardRow);
        return rows;
    }

    signal actionHovered(Item action)

    function rowById(rows, id) {
        for (let i = 0; i < rows.length; i++) {
            if (String(rows[i].id || "") === String(id || ""))
                return rows[i];
        }
        return null;
    }

    function ensureSelections() {
        if (!rowById(remoteRows, selectedDeviceId))
            selectedDeviceId = remoteRows.length > 0 ? remoteRows[0].id : "";
        if (!rowById(pendingRows, selectedPendingId))
            selectedPendingId = pendingRows.length > 0 ? pendingRows[0].id : "";
    }

    function deviceState(device) {
        if (device && device.paused)
            return "PAUSED";
        return device && device.connected ? "CONNECTED" : "DISCONNECTED";
    }

    function deviceStateColor(device) {
        if (device && device.paused)
            return warning;
        return device && device.connected ? success : Commons.Color.muted;
    }

    function deviceStateHelp(device) {
        var state = deviceState(device);
        if (state === "PAUSED")
            return "PAUSED · Connections disabled";
        if (state === "CONNECTED")
            return "CONNECTED · Available";
        return "DISCONNECTED";
    }

    function deviceOptions() {
        var options = [];
        for (let i = 0; i < remoteRows.length; i++) {
            let device = remoteRows[i];
            options.push({
                value: device.id,
                label: device.name,
                statusVisible: true,
                statusColor: deviceStateColor(device),
                statusHelpText: deviceStateHelp(device)
            });
        }
        return options;
    }

    function pendingOptions() {
        var options = [];
        for (let i = 0; i < pendingRows.length; i++)
            options.push({
                value: pendingRows[i].id,
                label: pendingRows[i].label
            });
        return options;
    }

    function openAdd() {
        addOpen = true;
        acceptOpen = false;
        foldersOpen = false;
        if (syncthing)
            syncthing.refresh();
    }

    function openAccept() {
        if (!selectedPending)
            return;
        acceptOpen = true;
        addOpen = false;
        foldersOpen = false;
    }

    function openFolders() {
        if (!selectedDevice)
            return;
        foldersOpen = true;
        addOpen = false;
        acceptOpen = false;
    }

    function closePopups() {
        deviceSelector.close();
        pendingRequests.close();
        addForm.closePopups();
        foldersForm.closePopups();
    }

    onRemoteRowsChanged: ensureSelections()
    onPendingRowsChanged: ensureSelections()
    Component.onCompleted: ensureSelections()

    Connections {
        target: root.syncthing
        function onFolderMutationNoticeChanged() {
            if (!root.submitting || !root.syncthing.folderMutationNotice)
                return;
            var deviceAdded = root.addOpen || root.acceptOpen;
            root.submitting = false;
            root.addOpen = false;
            root.acceptOpen = false;
            root.foldersOpen = false;
            if (deviceAdded)
                Qt.callLater(function () {
                    root.controller.scrollToTop();
                });
        }
        function onFolderMutationErrorChanged() {
            if (root.syncthing.folderMutationError)
                root.submitting = false;
        }
    }

    width: parent ? parent.width : implicitWidth
    spacing: Style.space(8)

    SharedWidgetToolbar {
        SharedWidgetDropdown {
            id: deviceSelector
            visible: root.remoteRows.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Style.spacing.controlHeight
            showLabel: false
            rowHeight: Style.spacing.controlHeight
            value: root.selectedDeviceId
            options: root.deviceOptions()
            interactive: root.remoteRows.length > 1
            foreground: root.foreground
            fontFamily: root.fontFamily
            hasCursor: root.keyboardCursor === deviceSelector
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(deviceSelector);
            }
            onChanged: function (value) {
                root.selectedDeviceId = value;
            }
        }

        Text {
            visible: root.remoteRows.length === 0
            Layout.fillWidth: true
            text: "No remote devices configured."
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
        }

        SharedWidgetIconButton {
            id: addDeviceButton
            glyph: "\uf067"
            helpText: "Add device"
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: root.syncthing && root.syncthing.online && !root.syncthing.folderMutationBusy
            hasCursor: root.keyboardCursor === addDeviceButton
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(addDeviceButton);
            }
            onClicked: {
                if (root.addOpen)
                    root.addOpen = false;
                else
                    root.openAdd();
            }
        }

        SharedWidgetIconButton {
            id: deviceFoldersButton
            visible: root.remoteRows.length > 0
            glyph: "󰉓"
            helpText: "View folder shared\nwith selected device"
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: root.selectedDevice && !root.syncthing.folderMutationBusy
            hasCursor: root.keyboardCursor === deviceFoldersButton
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(deviceFoldersButton);
            }
            onClicked: {
                if (root.foldersOpen)
                    root.foldersOpen = false;
                else
                    root.openFolders();
            }
        }

        SharedWidgetIconButton {
            id: removeDeviceButton
            glyph: "\uf00d"
            helpText: "Remove selected device"
            enabled: root.selectedDevice && root.syncthing && root.syncthing.online && !root.syncthing.folderMutationBusy
            foreground: root.urgent
            fontFamily: root.fontFamily
            hasCursor: root.keyboardCursor === removeDeviceButton
            onHovered: function (hovered) {
                if (hovered)
                    root.actionHovered(removeDeviceButton);
            }
            onClicked: root.controller.requestDeviceRemoval(root.selectedDevice)
        }
    }

    BodyTabDevicesCard {
        id: deviceCard
        visible: !!root.selectedDevice
        width: parent.width
        device: root.selectedDevice || ({})
        controller: root.controller
        online: root.syncthing ? root.syncthing.online : false
        mutationBusy: root.syncthing ? root.syncthing.folderMutationBusy : false
        actionBusy: root.syncthing && root.syncthing.folderMutationBusy && root.syncthing.folderMutationId === root.selectedDeviceId && (root.syncthing.folderMutationAction === "device-pause" || root.syncthing.folderMutationAction === "device-resume")
        stateLabel: root.deviceState(root.selectedDevice)
        stateColor: root.deviceStateColor(root.selectedDevice)
        foreground: root.foreground
        dim: root.dim
        warning: root.warning
        fontFamily: root.fontFamily
        keyboardCursor: root.keyboardCursor
        onActionHovered: function (action) {
            root.actionHovered(action);
        }
        onEditRequested: root.controller.openDeviceInWebUi()
        onPauseRequested: function (paused) {
            if (root.syncthing && root.selectedDevice)
                root.syncthing.setDevicePaused(root.selectedDevice.id, paused, root.selectedDevice.name);
        }
    }

    SharedWidgetCaption {
        visible: root.selectedDevice && root.selectedDevice.folderIds.length === 0 && !root.foldersOpen
        width: parent.width
        text: "No folders are shared. Use the \uf1e0-button to share a folder."
        color: root.warning
        fontFamily: root.fontFamily
        wrapMode: Text.WordWrap
    }

    BodyFormSideCard {
        panel: root.cardAnchor
        trigger: deviceFoldersButton
        shown: root.foldersOpen && root.selectedDevice && root.visible && root.controller.opened
        onOpened: foldersForm.reset()
        onClosed: {
            root.foldersOpen = false;
            foldersForm.reset();
        }

        contentItem: BodyTabDevicesFoldersForm {
            id: foldersForm
            controller: root.controller
            syncthing: root.syncthing
            device: root.selectedDevice
            submitting: root.submitting
            foreground: root.foreground
            urgent: root.urgent
            warning: root.warning
            fontFamily: root.fontFamily
            onCanceled: root.foldersOpen = false
            onSubmissionStarted: function (started) {
                root.submitting = started;
            }
        }
    }

    BodyFormSideCard {
        panel: root.cardAnchor
        trigger: addDeviceButton
        shown: root.addOpen && root.visible && root.controller.opened
        onOpened: addForm.reset()
        onClosed: {
            root.addOpen = false;
            addForm.reset();
        }

        contentItem: BodyTabDevicesAddForm {
            id: addForm
            controller: root.controller
            syncthing: root.syncthing
            submitting: root.submitting
            foreground: root.foreground
            dim: root.dim
            urgent: root.urgent
            warning: root.warning
            fontFamily: root.fontFamily
            onCanceled: root.addOpen = false
            onSubmissionStarted: function (started) {
                root.submitting = started;
            }
        }
    }

    BodyPendingRequests {
        id: pendingRequests
        title: "PENDING DEVICE REQUESTS"
        value: root.selectedPendingId
        options: root.pendingOptions()
        helpText: root.selectedPending ? "Remote device " + (root.selectedPending.name || root.selectedPending.shortId) + " attempted to connect." : ""
        acceptHelp: "Accept remote device connection"
        rejectHelp: "Dismiss incoming device request"
        actionsEnabled: root.selectedPending && !root.syncthing.folderMutationBusy
        foreground: root.foreground
        success: root.success
        urgent: root.urgent
        fontFamily: root.fontFamily
        keyboardCursor: root.keyboardCursor
        onActionHovered: function (action) {
            root.actionHovered(action);
        }
        onSelected: function (value) {
            root.selectedPendingId = value;
        }
        onAccepted: root.openAccept()
        onRejected: root.controller.requestPendingDeviceDismiss(root.selectedPending)
    }

    BodyFormSideCard {
        panel: root.cardAnchor
        trigger: pendingRequests.acceptButton
        shown: root.acceptOpen && root.selectedPending && root.visible && root.controller.opened
        onOpened: acceptForm.reset()
        onClosed: {
            root.acceptOpen = false;
            acceptForm.reset();
        }

        contentItem: BodyTabDevicesAcceptForm {
            id: acceptForm
            controller: root.controller
            syncthing: root.syncthing
            device: root.selectedPending
            submitting: root.submitting
            foreground: root.foreground
            dim: root.dim
            urgent: root.urgent
            fontFamily: root.fontFamily
            onCanceled: root.acceptOpen = false
            onSubmissionStarted: function (started) {
                root.submitting = started;
            }
        }
    }
}
