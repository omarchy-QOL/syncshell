pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ui"
import "ui/UiConstants.js" as UiConstants
import "models/PanelModel.js" as PanelModel
import "models/ThemePaletteModel.js" as ThemePaletteModel
import "../../shared/Paths.js" as Paths
import "Bridge.js" as Bridge

Panel {
    id: root

    ipcTarget: moduleName

    readonly property var directService: bar && bar.shell && moduleName ? bar.shell.serviceFor(moduleName) : null
    // Only used when the bar's lookup has nothing; see Bridge.js.
    property var bridgedService: null
    property var stopBridge: null
    readonly property var syncthing: directService || bridgedService
    readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
    readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
    readonly property color warning: syncthing ? syncthing.warning : ThemePaletteModel.DefaultYellow
    readonly property color success: syncthing ? syncthing.success : ThemePaletteModel.DefaultGreen
    readonly property color syncActivityColor: syncthing ? syncthing.syncActivityColor : ThemePaletteModel.DefaultCyan
    readonly property color dim: Qt.darker(foreground, 1.5)
    readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
    readonly property string homePath: Quickshell.env("HOME")
    readonly property string folderPickerScript: Paths.localFilePath(Qt.resolvedUrl("scripts/syncthing-folder-picker.sh"))
    readonly property bool folderPickerRunning: folderPickerProcess.running
    property bool moreOpen: false
    property bool settingsMenuOpen: false
    property bool removalConfirmOpen: false
    property int settingsSelectedIndex: 0
    property bool addOpen: false
    property bool addIdEdited: false
    property bool addLabelFromOffer: false
    property bool addSubmissionPending: false
    property bool folderShareOpen: false
    property bool preserveStateForFolderPicker: false
    property string currentFolderId: ""
    property bool folderShowReady: true
    property bool folderShowActive: true
    property bool folderShowErrors: true
    property bool folderShowPaused: true
    property bool folderShowUnknown: true
    property string folderSortMode: "name"
    // A view changed here is saved when its menu or the panel closes; until
    // then a settings reload must not undo it.
    property bool folderViewDirty: false
    property bool applyingSavedFolderView: false
    property string selectedPendingOffer: ""
    property string folderConfirmAction: ""
    property string folderConfirmId: ""
    property string folderConfirmDeviceId: ""
    property string folderConfirmLabel: ""
    property var folderCreationArgs: null
    readonly property bool folderConfirmOpen: folderConfirmAction !== ""
    property string deviceConfirmAction: ""
    property string deviceConfirmId: ""
    property string deviceConfirmName: ""
    readonly property bool deviceConfirmOpen: deviceConfirmAction !== ""
    property string folderPickerOutput: ""
    property string folderPickerError: ""
    property string displayedNotice: ""
    property bool noticeShown: false
    readonly property var folderRows: buildFolderRows()
    readonly property var currentFolderRow: folderById(currentFolderId)
    readonly property var pendingOfferRows: pendingOfferOptions()
    readonly property double trackedBytes: folderTotal("globalBytes")
    readonly property int trackedFiles: folderTotal("globalFiles")
    readonly property int scanningFolderCount: folderStateCount("scanning")
    readonly property int pausedFolderCount: folderStateCount("paused")
    readonly property int rescannableFolderCount: Math.max(0, folderRows.length - pausedFolderCount)
    readonly property bool rescanMutationBusy: syncthing && syncthing.folderMutationBusy && (syncthing.folderMutationAction === "rescan" || syncthing.folderMutationAction === "rescan-all")
    readonly property bool syncInProgress: syncthing ? syncthing.syncingFolderCount > 0 || syncthing.syncingFiles.length > 0 || rescanMutationBusy : false
    readonly property bool busy: syncthing ? syncthing.refreshing || syncInProgress : false
    readonly property bool hasProblems: syncthing ? syncthing.folderProblemCount > 0 : false
    readonly property string iconVariant: {
        if (!syncthing || !syncthing.canUseRuntime || syncthing.phase.indexOf("core-") === 0)
            return "notify";
        if (syncthing.serviceAvailable && !syncthing.serviceActive)
            return "pause";
        if (syncthing.phase === "error" || hasProblems)
            return "notify";
        if (busy)
            return "sync";
        return "default";
    }
    readonly property bool themedIcon: !syncthing || syncthing.iconStyle === "themed"
    readonly property url syncthingIconSource: Qt.resolvedUrl("../../assets/status-" + iconVariant + ".svg")
    readonly property url themedIconSource: Qt.resolvedUrl("../../assets/mono/status-" + iconVariant + ".svg")
    readonly property string tooltip: {
        if (!syncthing)
            return "Syncthing unavailable";
        if (iconVariant === "sync" && syncInProgress) {
            return "Syncthing: Sync in progress...";
        }
        return "Syncthing: " + syncthing.summaryText;
    }
    readonly property string toggleHint: syncthing && syncthing.serviceActive ? "Stop syncing" : "Start syncing"
    readonly property bool managedStop: syncthing && syncthing.serviceAvailable && !syncthing.serviceActive
    readonly property string visibleError: {
        if (folderPickerError)
            return folderPickerError;
        if (!syncthing)
            return "";
        var quiet = (managedStop || syncthing.serviceActionRunning) && syncthing.phase.indexOf("core-") !== 0;
        return syncthing.folderMutationError || syncthing.packageError || syncthing.settingsError || syncthing.controlError || ((quiet || syncthing.installationState === "missing") ? "" : syncthing.lastError) || "";
    }
    readonly property string visibleNotice: syncthing ? syncthing.folderMutationNotice || syncthing.settingsNotice : ""
    readonly property int visibleNoticeDurationMs: syncthing && syncthing.folderMutationNotice !== "" ? syncthing.folderMutationNoticeVisibleMs : UiConstants.NOTICE_VISIBLE_MS
    readonly property string visibleWarning: {
        if (syncthing && syncthing.installationState === "missing")
            return "Syncthing is not installed. Open More to install it.";
        if (managedStop)
            return syncthing.summaryText;
        return syncthing ? syncthing.recoveryWarning || syncthing.serviceStateWarning : "";
    }
    readonly property bool serviceStateDialogOpen: syncthing && syncthing.serviceStateDrift
    readonly property bool settingsMigrationOpen: syncthing && syncthing.settingsMigrationOpen

    onSettingsMigrationOpenChanged: {
        if (settingsMigrationOpen) {
            closeTransientViews();
            settingsMenuOpen = false;
            open();
        }
    }
    readonly property string visibleSyncActivity: syncthing ? syncthing.syncActivity : ""
    readonly property string visibleSyncDots: syncthing ? syncthing.syncActivityDots : ""
    readonly property string visibleSyncAction: syncthing ? syncthing.syncActivityAction : ""
    readonly property string visibleSyncDetail: syncthing ? syncthing.syncActivityDetail : ""
    readonly property string localDeviceName: PanelModel.localDeviceName(syncthing, Quickshell.env("HOSTNAME"))

    function showNotice(message, visibleMs) {
        displayedNotice = message;
        noticeShown = true;
        noticeFadeTimer.stop();
        noticeDisplayTimer.interval = Number(visibleMs) > 0 ? Math.round(Number(visibleMs)) : UiConstants.NOTICE_VISIBLE_MS;
        noticeDisplayTimer.restart();
    }

    function chooseServiceStateAction(index) {
        if (syncthing)
            syncthing.chooseServiceStateAction(index);
    }

    function configureService() {
        if (!syncthing)
            return;
        syncthing.setRefreshInterval(setting("refreshIntervalSec", 60));
    }

    function buildFolderRows() {
        return PanelModel.buildFolderRows(syncthing, homePath);
    }

    function folderTotal(key) {
        return PanelModel.total(folderRows, key);
    }

    function folderStateCount(key) {
        return PanelModel.stateCount(folderRows, key);
    }

    function formatCount(value) {
        return PanelModel.formatCount(value);
    }

    function formatBytes(value) {
        return PanelModel.formatBytes(value);
    }

    function folderErrorText(folder) {
        return PanelModel.folderErrorText(folder);
    }

    function showFolderErrors(folderId) {
        currentFolderId = folderId;
        moreOpen = !moreOpen;
        if (moreOpen) {
            Qt.callLater(function () {
                popup.scrollToMore();
            });
        }
    }

    function scrollToTop() {
        popup.scrollToTop();
    }

    function toggleFolderSharing() {
        var opening = !folderShareOpen;
        if (opening && addOpen)
            closeAddFolder();
        folderShareOpen = opening;
    }

    function showBarTooltip() {
        if (!bar || !button.tooltipHovered || tooltip === "")
            return;
        bar.showTooltip(button, tooltip);
    }

    function folderMeta(folder) {
        return PanelModel.folderMeta(folder, folderRescanning(folder));
    }

    function folderState(folder) {
        if (syncthing && !syncthing.online)
            return "UNKNOWN";
        return PanelModel.folderState(folder, syncthing ? syncthing.recentlyLinkedFolderId : "", folderHasActivity(folder), folderRescanning(folder));
    }

    function folderStateColor(folder) {
        var state = folderState(folder);
        if (state === "UNLINKED")
            return warning;
        if (state === "SCANNING")
            return warning;
        if (state === "SCAN+SYNC")
            return warning;
        if (state === "SYNCING")
            return warning;
        if (state === "UNKNOWN")
            return Commons.Color.muted;
        if (state === "ERROR")
            return urgent;
        return success;
    }

    function folderHasActivity(folder) {
        return folder && syncthing && visibleSyncActivity !== "" && syncthing.syncActivityFolderId === folder.id;
    }

    function folderRescanning(folder) {
        if (!folder || !syncthing || folder.paused)
            return false;
        if (!syncthing.folderMutationBusy)
            return false;
        if (syncthing.folderMutationAction === "rescan" && syncthing.folderMutationId === String(folder.id || ""))
            return true;
        if (syncthing.folderMutationAction !== "rescan-all")
            return false;
        if (folder.scanning)
            return true;
        return scanningFolderCount === 0;
    }

    function currentFolder() {
        return currentFolderRow;
    }

    function folderById(folderId) {
        return PanelModel.folderById(folderRows, folderId);
    }

    function ensureCurrentFolder() {
        if (folderById(currentFolderId))
            return;
        currentFolderId = folderRows.length > 0 ? folderRows[0].id : "";
    }

    function folderOptions() {
        return PanelModel.folderOptions(folderRows, homePath);
    }

    function folderDisplayLabel(folderId) {
        var options = folderOptions();
        for (let i = 0; i < options.length; i++) {
            if (options[i].value === folderId)
                return options[i].label;
        }
        var folder = folderById(folderId);
        return folder ? folder.label : "";
    }

    function folderGroupVisible(group) {
        if (group === "ready")
            return folderShowReady;
        if (group === "active")
            return folderShowActive;
        if (group === "errors")
            return folderShowErrors;
        if (group === "paused")
            return folderShowPaused;
        if (group === "unknown")
            return folderShowUnknown;
        return true;
    }

    function setFolderGroupVisible(group, visible) {
        if (group === "ready")
            folderShowReady = visible;
        else if (group === "active")
            folderShowActive = visible;
        else if (group === "errors")
            folderShowErrors = visible;
        else if (group === "paused")
            folderShowPaused = visible;
        else if (group === "unknown")
            folderShowUnknown = visible;
    }

    function setAllFolderGroups(visible) {
        folderShowReady = visible;
        folderShowActive = visible;
        folderShowErrors = visible;
        folderShowPaused = visible;
        folderShowUnknown = visible;
    }

    function resetFolderView() {
        setAllFolderGroups(true);
        folderSortMode = "name";
    }

    function shownFolderGroups() {
        var shown = [];
        if (folderShowReady)
            shown.push("ready");
        if (folderShowActive)
            shown.push("active");
        if (folderShowErrors)
            shown.push("errors");
        if (folderShowPaused)
            shown.push("paused");
        if (folderShowUnknown)
            shown.push("unknown");
        return shown;
    }

    function applySavedFolderView() {
        if (!syncthing || folderViewDirty)
            return;
        var groups = syncthing.folderFilters || [];
        applyingSavedFolderView = true;
        folderSortMode = syncthing.folderSort === "active-first" ? "active" : syncthing.folderSort === "errors-first" ? "errors" : "name";
        folderShowReady = groups.indexOf("ready") >= 0;
        folderShowActive = groups.indexOf("active") >= 0;
        folderShowErrors = groups.indexOf("errors") >= 0;
        folderShowPaused = groups.indexOf("paused") >= 0;
        folderShowUnknown = groups.indexOf("unknown") >= 0;
        applyingSavedFolderView = false;
    }

    function persistFolderView() {
        if (!syncthing || !folderViewDirty)
            return;
        var sort = folderSortMode === "active" ? "active-first" : folderSortMode === "errors" ? "errors-first" : "name";
        if (syncthing.setFolderView(sort, shownFolderGroups()))
            folderViewDirty = false;
    }

    function markFolderViewChanged() {
        if (!applyingSavedFolderView)
            folderViewDirty = true;
    }

    onFolderSortModeChanged: markFolderViewChanged()
    onFolderShowReadyChanged: markFolderViewChanged()
    onFolderShowActiveChanged: markFolderViewChanged()
    onFolderShowErrorsChanged: markFolderViewChanged()
    onFolderShowPausedChanged: markFolderViewChanged()
    onFolderShowUnknownChanged: markFolderViewChanged()

    function folderViewOptions() {
        var labels = folderOptions();
        var options = [];
        for (let i = 0; i < labels.length; i++) {
            let folder = folderById(labels[i].value);
            let state = folderState(folder);
            let group = PanelModel.folderStateGroup(state);
            if (!folderGroupVisible(group))
                continue;
            options.push({
                value: labels[i].value,
                label: labels[i].label,
                state: state,
                group: group,
                statusVisible: true,
                statusColor: folderStateColor(folder),
                statusHelpText: PanelModel.folderStateHelpText(state)
            });
        }
        return PanelModel.sortFolderOptions(options, folderSortMode);
    }

    function deviceOptions() {
        return PanelModel.deviceOptions(syncthing);
    }

    function remoteDeviceRows() {
        return PanelModel.remoteDeviceRows(syncthing);
    }

    function pendingDeviceRows() {
        return PanelModel.pendingDeviceRows(syncthing);
    }

    function nearbyDeviceOptions() {
        return PanelModel.nearbyDeviceOptions(syncthing);
    }

    function requestPendingDeviceDismiss(device) {
        if (!device || !syncthing || syncthing.folderMutationBusy)
            return;
        deviceConfirmId = String(device.id || "");
        deviceConfirmName = String(device.name || "") || PanelModel.shortDeviceId(device.id);
        deviceConfirmAction = "dismiss";
    }

    function requestDeviceRemoval(device) {
        if (!device || !syncthing || syncthing.folderMutationBusy)
            return;
        deviceConfirmId = String(device.id || "");
        deviceConfirmName = String(device.name || "") || PanelModel.shortDeviceId(device.id);
        deviceConfirmAction = "remove";
    }

    function confirmDeviceAction() {
        var action = deviceConfirmAction;
        var id = deviceConfirmId;
        var name = deviceConfirmName;
        cancelDeviceAction();
        if (!syncthing)
            return;
        if (action === "dismiss")
            syncthing.dismissPendingDevice(id, name);
        else if (action === "remove")
            syncthing.removeDevice(id, name);
    }

    function cancelDeviceAction() {
        deviceConfirmAction = "";
        deviceConfirmId = "";
        deviceConfirmName = "";
    }

    function pendingOfferOptions() {
        return PanelModel.pendingOfferOptions(syncthing);
    }

    function pendingFolderOptions() {
        return [
            {
                value: "",
                label: "Create a new folder identity"
            }
        ].concat(pendingOfferRows);
    }

    function ensurePendingOfferSelection() {
        for (let i = 0; i < pendingOfferRows.length; i++) {
            if (pendingOfferRows[i].value === selectedPendingOffer)
                return;
        }
        selectedPendingOffer = pendingOfferRows.length > 0 ? pendingOfferRows[0].value : "";
    }

    function encryptedPendingOfferCount() {
        return PanelModel.encryptedPendingOfferCount(syncthing);
    }

    function pathLabel(path) {
        return PanelModel.pathLabel(path);
    }

    function openAddFolder() {
        if (!syncthing || !syncthing.online || syncthing.folderMutationBusy)
            return;
        syncthing.clearFolderMutationMessage();
        addOpen = true;
        addIdEdited = false;
        addLabelFromOffer = false;
        addSubmissionPending = false;
        folderShareOpen = false;
        popup.resetAddForm();
        syncthing.requestFolderIdSuggestion();
        Qt.callLater(function () {
            popup.focusAddPath();
        });
    }

    function closeAddFolder() {
        if (syncthing && syncthing.folderMutationBusy && syncthing.folderMutationAction === "add")
            return;
        addOpen = false;
        folderShareOpen = false;
        addSubmissionPending = false;
        popup.focusPanel();
    }

    function resetTransientState() {
        moreOpen = false;
        settingsMenuOpen = false;
        removalConfirmOpen = false;
        addOpen = false;
        addIdEdited = false;
        addLabelFromOffer = false;
        addSubmissionPending = false;
        cancelFolderAction();
        cancelDeviceAction();
        folderPickerError = "";
        popup.closeTransientPopups();
    }

    function applyPendingFolder(value) {
        var selected = String(value || "");
        popup.selectedDeviceIds = [];
        if (!selected) {
            addIdEdited = false;
            popup.addIdText = "";
            if (addLabelFromOffer)
                popup.addLabelText = "";
            addLabelFromOffer = false;
            if (syncthing)
                syncthing.requestFolderIdSuggestion();
            return;
        }
        var choice;
        try {
            choice = JSON.parse(selected);
        } catch (error) {
            return;
        }
        if (!(choice instanceof Array) || choice.length !== 2)
            return;
        var id = String(choice[0] || "");
        var deviceId = String(choice[1] || "");
        var pending = syncthing && syncthing.pendingFolders ? syncthing.pendingFolders[id] || ({}) : ({});
        var offeredBy = pending.offeredBy || ({});
        var offer = offeredBy[deviceId] || ({});
        addIdEdited = true;
        popup.addIdText = id;
        popup.addLabelText = String(offer.label || id);
        addLabelFromOffer = true;
        popup.selectedDeviceIds = deviceId ? [deviceId] : [];
    }

    function acceptPendingFolderOffer(value) {
        var selected = String(value || "");
        if (!selected)
            return;
        openAddFolder();
        if (!addOpen)
            return;
        popup.pendingFolderValue = selected;
        applyPendingFolder(selected);
        Qt.callLater(function () {
            popup.focusAddPath();
        });
    }

    function requestPendingFolderDismiss(value) {
        var selected = String(value || "");
        if (!selected || !syncthing || syncthing.folderMutationBusy)
            return;
        var choice;
        try {
            choice = JSON.parse(selected);
        } catch (error) {
            return;
        }
        if (!(choice instanceof Array) || choice.length !== 2)
            return;
        folderConfirmId = String(choice[0] || "");
        folderConfirmDeviceId = String(choice[1] || "");
        folderConfirmLabel = folderConfirmId;
        for (let i = 0; i < pendingOfferRows.length; i++) {
            if (pendingOfferRows[i].value === selected) {
                folderConfirmLabel = pendingOfferRows[i].label + (pendingOfferRows[i].trailingText ? " " + pendingOfferRows[i].trailingText : "");
                break;
            }
        }
        if (folderConfirmId && folderConfirmDeviceId)
            folderConfirmAction = "dismiss-offer";
    }

    function selectedPendingDeviceId() {
        var value = String(popup.pendingFolderValue || "");
        if (!value)
            return "";
        try {
            let choice = JSON.parse(value);
            if (!(choice instanceof Array) || choice.length !== 2)
                return "";
            let deviceId = String(choice[1] || "");
            return popup.selectedDeviceIds.indexOf(deviceId) >= 0 ? deviceId : "";
        } catch (error) {
            return "";
        }
    }

    function submitAddFolder() {
        if (!syncthing || syncthing.folderMutationBusy)
            return;
        var label = String(popup.addLabelText || "").trim();
        if (!label)
            label = pathLabel(popup.addPathText);
        currentFolderId = String(popup.addIdText || "").trim();
        addSubmissionPending = syncthing.addFolder(String(popup.addPathText || "").trim(), label, popup.addIdText, popup.selectedDeviceIds, selectedPendingDeviceId());
    }

    function requestForget(folder) {
        if (!folder || !folder.paused || !syncthing || syncthing.folderMutationBusy)
            return;
        currentFolderId = folder.id;
        folderConfirmId = folder.id;
        folderConfirmAction = "forget";
    }

    function requestFolderLinkChange(folder, linked) {
        if (!folder || !syncthing || syncthing.folderMutationBusy)
            return;
        currentFolderId = folder.id;
        folderConfirmId = folder.id;
        folderConfirmAction = linked ? "link" : "unlink";
    }

    function confirmFolderAction() {
        var action = folderConfirmAction;
        var id = folderConfirmId;
        var deviceId = folderConfirmDeviceId;
        var label = folderConfirmLabel;
        var creation = folderCreationArgs;
        cancelFolderAction();
        if (!syncthing)
            return;
        if (action === "create" && creation) {
            addSubmissionPending = syncthing.addFolder(creation.path, creation.label, creation.folderId, creation.deviceIds, creation.pendingDeviceId, true);
        } else if (action === "dismiss-offer")
            syncthing.dismissPendingFolder(id, deviceId, label);
        else if (action === "forget")
            syncthing.forgetFolder(id);
        else
            syncthing.setFolderLinked(id, action === "link");
    }

    function cancelFolderAction() {
        folderConfirmAction = "";
        folderConfirmId = "";
        folderConfirmDeviceId = "";
        folderConfirmLabel = "";
        folderCreationArgs = null;
    }

    function openWebUi() {
        if (syncthing && syncthing.online)
            syncthing.openWebUi();
    }

    function openDeviceInWebUi() {
        if (syncthing && syncthing.online)
            syncthing.openWebUi();
    }

    function openSettingsMenu() {
        closeTransientViews();
        settingsSelectedIndex = 0;
        settingsMenuOpen = true;
        Qt.callLater(function () {
            popup.focusPanel();
        });
    }

    function chooseSettingsPort(index) {
        if (!syncthing)
            return;
        if (index === 0)
            syncthing.autoPortSettings();
        else if (index === 1)
            syncthing.manualPortSettings();
        else
            syncthing.cancelSettingsMigration();
    }

    function closeSettingsMenu() {
        removalConfirmOpen = false;
        settingsMenuOpen = false;
        popup.focusPanel();
    }

    function closeTransientViews() {
        moreOpen = false;
        addOpen = false;
        cancelFolderAction();
        popup.closeTransientPopups();
    }

    function moveSettingsSelection(offset) {
        settingsSelectedIndex = (settingsSelectedIndex + (offset > 0 ? 1 : 2)) % 3;
    }

    function activateSettingsSelection() {
        if (settingsSelectedIndex === 0) {
            settingsMenuOpen = false;
            if (syncthing)
                syncthing.openSettings();
        } else if (settingsSelectedIndex === 1) {
            removalConfirmOpen = true;
        } else
            closeSettingsMenu();
    }

    function requestSelfRemoval(deletePluginSettings) {
        if (!syncthing)
            return;
        syncthing.requestSelfRemoval(deletePluginSettings);
    }

    function openFolder(folder) {
        var path = Paths.resolveFolderPath(folder ? folder.path : "", homePath);
        if (!path)
            return;
        Quickshell.execDetached(["uwsm-app", "--", "xdg-open", path]);
    }

    function browseForFolder() {
        if (folderPickerProcess.running)
            return;
        folderPickerOutput = "";
        folderPickerError = "";
        folderPickerProcess.command = ["bash", folderPickerScript];
        preserveStateForFolderPicker = true;
        close();
        folderPickerProcess.running = true;
    }

    function toggleSyncing() {
        if (syncthing && syncthing.canControlService && !syncthing.serviceActionRunning)
            syncthing.toggleService();
    }

    function installationAction() {
        if (syncthing && syncthing.installationState === "missing") {
            syncthing.installSyncthing();
        }
    }

    function openSyncthingPackageDocumentation() {
        Qt.openUrlExternally("https://omarchy.org/manual/other-packages/");
    }

    onSyncthingChanged: configureService()
    onSettingsChanged: configureService()
    onFolderRowsChanged: ensureCurrentFolder()
    onPendingOfferRowsChanged: ensurePendingOfferSelection()
    onVisibleNoticeChanged: {
        if (visibleNotice !== "") {
            showNotice(visibleNotice, visibleNoticeDurationMs);
        } else if (displayedNotice !== "") {
            noticeDisplayTimer.stop();
            noticeShown = false;
            noticeFadeTimer.restart();
        }
    }
    onOpenedChanged: {
        if (opened) {
            if (syncthing) {
                syncthing.recheckSettings();
                syncthing.refresh();
            }
            ensureCurrentFolder();
            popup.resetKeyboardCursor();
            popup.scrollToTop();
            Qt.callLater(function () {
                popup.focusPanel();
            });
        } else {
            persistFolderView();
        }
        if (!opened && !preserveStateForFolderPicker) {
            if (settingsMigrationOpen)
                syncthing.cancelSettingsMigration();
            resetTransientState();
        }
    }
    Component.onCompleted: {
        stopBridge = Bridge.watch(service => root.bridgedService = service);
        configureService();
        applySavedFolderView();
    }
    Component.onDestruction: {
        if (stopBridge)
            stopBridge();
    }

    Timer {
        id: noticeDisplayTimer
        interval: UiConstants.NOTICE_VISIBLE_MS
        repeat: false
        onTriggered: {
            root.noticeShown = false;
            noticeFadeTimer.restart();
        }
    }

    Timer {
        id: noticeFadeTimer
        interval: UiConstants.NOTICE_FADE_MS
        repeat: false
        onTriggered: {
            if (root.noticeShown)
                return;
            var expired = root.displayedNotice;
            root.displayedNotice = "";
            if (root.syncthing && root.syncthing.folderMutationNotice === expired) {
                root.syncthing.clearFolderMutationNotice();
            }
            if (root.syncthing && root.syncthing.settingsNotice === expired) {
                root.syncthing.clearSettingsNotice();
            }
        }
    }

    Connections {
        target: root.syncthing

        function onFolderSortChanged() {
            root.applySavedFolderView();
        }

        function onFolderFiltersChanged() {
            root.applySavedFolderView();
        }

        function onFolderDirectoryRequired(args) {
            root.addSubmissionPending = false;
            if (!root.addOpen || !root.opened)
                return;
            root.folderCreationArgs = args;
            root.folderConfirmAction = "create";
            popup.closeTransientPopups();
            popup.focusPanel();
        }

        function onFolderIdSuggestionChanged() {
            if (root.addOpen && !root.addIdEdited && popup.pendingFolderValue === "") {
                popup.addIdText = root.syncthing.folderIdSuggestion;
            }
        }

        function onFolderMutationNoticeChanged() {
            if (root.addSubmissionPending && root.syncthing.folderMutationNotice !== "") {
                root.addOpen = false;
                root.addSubmissionPending = false;
                popup.focusPanel();
            }
        }

        function onFolderMutationErrorChanged() {
            if (root.syncthing.folderMutationError !== "") {
                root.addSubmissionPending = false;
            }
        }
    }

    Process {
        id: folderPickerProcess
        command: []

        stdout: StdioCollector {
            id: folderPickerStdout
            waitForEnd: true
            onStreamFinished: root.folderPickerOutput = text
        }

        onExited: function (exitCode, exitStatus) {
            var selected = String(root.folderPickerOutput || folderPickerStdout.text || "").trim();
            if (exitCode === 0 && selected) {
                let path = Paths.localFilePath(selected);
                popup.addPathText = path;
                if (!popup.addLabelText)
                    popup.addLabelText = root.pathLabel(path);
            } else if (exitCode !== 0) {
                root.folderPickerError = "Folder chooser failed; enter the path manually.";
            }
            Qt.callLater(function () {
                root.preserveStateForFolderPicker = false;
                root.open();
                if (root.addOpen) {
                    Qt.callLater(function () {
                        popup.focusAddPath();
                    });
                }
            });
        }
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    Timer {
        id: barTooltipTimer
        interval: UiConstants.TOOLTIP_DELAY_MS
        onTriggered: root.showBarTooltip()
    }

    // WidgetButton, not BarIconButton: the host fits the mark's width, which
    // includes the side nodes, so its ring would draw smaller than round glyphs.
    // Sizing the ring to the theme's icon size keeps it optically level.
    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        labelVisible: false
        hasVisualContent: true
        fixedWidth: vertical ? -1 : Style.bar.iconSlot
        fixedHeight: vertical ? Style.bar.iconSlot : -1

        Item {
            id: iconBox
            // A raster drawn at fractional device pixels is resampled and blurs,
            // so size and place it on whole pixels. Qt's Screen ratio is
            // integral; the window carries the fractional one.
            readonly property real dpr: Window.window ? Window.window.devicePixelRatio : 1
            // The mono view box is 14.5 units; the ring spans 13.31 of them. The
            // branded disc shares the box so both styles read the same size.
            readonly property real logicalSize: Style.bar.iconSize * 14.5 / 13.31
            property real snapX: 0
            property real snapY: 0

            function align() {
                var p = button.mapToItem(null, (button.width - width) / 2, (button.height - height) / 2);
                snapX = Math.round(p.x * dpr) / dpr - p.x;
                snapY = Math.round(p.y * dpr) / dpr - p.y;
            }

            width: Math.round(logicalSize * dpr) / dpr
            height: width
            x: (button.width - width) / 2 + snapX
            y: (button.height - height) / 2 + snapY
            scale: button.pressScale
            opacity: root.syncthing && root.syncthing.online ? 1.0 : 0.55

            // The bar moves widgets as neighbours resize; re-snap before each frame.
            Connections {
                target: iconBox.Window.window
                function onAfterAnimating() {
                    iconBox.align();
                }
            }

            // Keep the effect warm under the brand icon for reliable live switches.
            SharedWidgetMonoIcon {
                anchors.fill: parent
                source: root.themedIconSource
                tint: button.foreground
            }

            Image {
                anchors.fill: parent
                source: root.syncthingIconSource
                sourceSize.width: width
                sourceSize.height: height
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: !root.themedIcon
            }
        }
        active: root.hasProblems
        tooltipText: ""
        onTooltipHoveredChanged: {
            if (tooltipHovered)
                barTooltipTimer.restart();
            else {
                barTooltipTimer.stop();
                if (root.bar)
                    root.bar.hideTooltip(button);
            }
        }
        onPressed: root.toggle()
    }

    SyncshellPanelPopup {
        id: popup
        anchorItem: button
        controller: root
        owner: root
        bar: root.bar
        open: root.opened
    }
}
