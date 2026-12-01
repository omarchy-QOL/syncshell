package session

import (
	"encoding/json"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// minHydrationInterval bounds how often structural events may trigger a full
// hydration. Every hydration issues per-folder status requests, which are
// expensive on large folders, so bursts of events collapse into one trailing
// refresh instead of one refresh per event batch.
var minHydrationInterval = 5 * time.Second

// eventEffect describes what a batch of events requires beyond activity.
type eventEffect struct {
	hydrate    bool // authoritative state must be reloaded from the REST API
	invalidate bool // cached remote sharing states may be stale
}

// classifyEvents decides which events can be applied from their payload and
// which need an authoritative reload. Payload-complete events (FolderSummary,
// StateChanged, FolderCompletion) are patched in place by applyEventPatches.
func classifyEvents(events []syncthing.Event) eventEffect {
	var effect eventEffect
	for _, event := range events {
		switch event.Type {
		case "RemoteDownloadProgress", "DownloadProgress", "ItemStarted",
			"ItemFinished", "LocalIndexUpdated", "FolderScanProgress",
			"FolderSummary", "StateChanged", "FolderCompletion":
			// Activity-only or patched from payload.
		case "ClusterConfigReceived", "ConfigSaved", "DeviceConnected",
			"DeviceDisconnected", "DevicePaused", "DeviceResumed",
			"FolderPaused", "FolderResumed", "StartupComplete":
			effect.hydrate = true
			effect.invalidate = true
		default:
			effect.hydrate = true
		}
	}
	return effect
}

// requiresHydration reports whether events need an authoritative reload.
func requiresHydration(events []syncthing.Event) bool {
	return classifyEvents(events).hydrate
}

type folderSummaryEvent struct {
	Folder  string                  `json:"folder"`
	Summary *syncthing.FolderStatus `json:"summary"`
}

type stateChangedEvent struct {
	Folder string `json:"folder"`
	From   string `json:"from"`
	To     string `json:"to"`
	Error  string `json:"error"`
}

type folderCompletionEvent struct {
	Folder      string `json:"folder"`
	Device      string `json:"device"`
	RemoteState string `json:"remoteState"`
}

// applyEventPatches applies payload-complete folder events to the current
// state without any REST requests. It reports whether the state changed and
// whether a payload was insufficient so that a full hydration is required.
func (s *Session) applyEventPatches(events []syncthing.Event, now time.Time) (bool, bool) {
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	if s.current.Revision == 0 {
		return false, false
	}
	state := &s.current.State
	changed, hydrate := false, false
	for _, event := range events {
		switch event.Type {
		case "FolderSummary":
			var data folderSummaryEvent
			folder := (*Folder)(nil)
			if json.Unmarshal(event.Data, &data) == nil && data.Summary != nil {
				folder = folderRef(state.Folders, boundedIdentifier(data.Folder))
			}
			if folder == nil {
				hydrate = true
				continue
			}
			next := folder.Status
			next.State = boundedLabel(data.Summary.State)
			next.Error = boundedError(data.Summary.Error)
			next.PullErrors = data.Summary.PullErrors
			next.NeedTotalItems = data.Summary.NeedTotalItems
			next.NeedBytes = data.Summary.NeedBytes
			next.GlobalFiles = data.Summary.GlobalFiles
			next.GlobalBytes = data.Summary.GlobalBytes
			if next.PullErrors != folder.Status.PullErrors {
				hydrate = true // the bounded error list must be reloaded
			}
			if !folderStatusEqual(folder.Status, next) {
				folder.Status = next
				changed = true
			}
		case "StateChanged":
			var data stateChangedEvent
			folder := (*Folder)(nil)
			if json.Unmarshal(event.Data, &data) == nil && data.To != "" {
				folder = folderRef(state.Folders, boundedIdentifier(data.Folder))
			}
			if folder == nil {
				hydrate = true
				continue
			}
			if data.To == "error" || data.From == "error" {
				hydrate = true // error text and lists come from the REST API
			}
			if next := boundedLabel(data.To); folder.Status.State != next {
				folder.Status.State = next
				changed = true
			}
		case "FolderCompletion":
			var data folderCompletionEvent
			if json.Unmarshal(event.Data, &data) != nil || data.Folder == "" || data.Device == "" {
				continue
			}
			if !knownRemoteState(data.RemoteState) {
				continue
			}
			folderID, deviceID := boundedIdentifier(data.Folder), boundedIdentifier(data.Device)
			s.storeRemoteSharing(folderID, deviceID, data.RemoteState, now)
			folder := folderRef(state.Folders, folderID)
			if folder == nil || folder.Paused {
				continue
			}
			for index := range folder.Devices {
				member := &folder.Devices[index]
				if member.ID == deviceID && member.RemoteState != data.RemoteState {
					member.RemoteState = data.RemoteState
					changed = true
				}
			}
		}
	}
	if changed {
		state.Counts = normalizedCounts(state.Devices, state.Folders, state.Identity.DeviceID)
		s.current.Revision++
	}
	return changed, hydrate
}

func folderStatusEqual(a, b FolderStatus) bool {
	return a.State == b.State && a.Error == b.Error && a.PullErrors == b.PullErrors &&
		a.NeedTotalItems == b.NeedTotalItems && a.NeedBytes == b.NeedBytes &&
		a.GlobalFiles == b.GlobalFiles && a.GlobalBytes == b.GlobalBytes
}

func knownRemoteState(state string) bool {
	switch state {
	case "valid", "paused", "notSharing":
		return true
	}
	return false
}

// folderRef returns a pointer into folders for in-place patching.
func folderRef(folders []Folder, folderID string) *Folder {
	for index := range folders {
		if folders[index].ID == folderID {
			return &folders[index]
		}
	}
	return nil
}
