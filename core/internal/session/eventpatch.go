package session

import (
	"encoding/json"
	"slices"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// eventEffect is what a batch of events requires beyond activity reporting.
type eventEffect struct {
	changed bool // public state was patched
	hydrate bool // the payload is not enough, reload through REST
}

// applyEvents patches the current state from event payloads, as Syncthing's
// own GUI does. It counts what it patched, so a refresh that was reading
// Syncthing meanwhile keeps these newer values when it merges.
func (s *Session) applyEvents(events []syncthing.Event) eventEffect {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	var total eventEffect
	for _, event := range events {
		effect := s.applyEvent(event)
		total.changed = total.changed || effect.changed
		total.hydrate = total.hydrate || effect.hydrate
	}
	if total.changed {
		state := &s.current.State
		state.Counts = normalizedCounts(state.Devices, state.Folders, state.Identity.DeviceID)
		s.current.Revision++
	}
	return total
}

// applyEvent is the only place that decides what one event means for state.
func (s *Session) applyEvent(event syncthing.Event) eventEffect {
	switch event.Type {
	case "RemoteDownloadProgress", "DownloadProgress", "ItemStarted",
		"ItemFinished", "LocalIndexUpdated":
		return eventEffect{} // activity only
	case "FolderSummary":
		return s.applyFolderSummary(event.Data)
	case "StateChanged":
		return s.applyStateChanged(event.Data)
	case "FolderErrors":
		return s.applyFolderErrors(event.Data)
	case "FolderCompletion":
		return s.applyFolderCompletion(event.Data)
	case "ConfigSaved":
		// Syncthing changes a remote folder state only when that device sends
		// its cluster config, never on a local save. A pair that left and
		// came back is asked again by the hydration itself.
		return eventEffect{hydrate: true}
	default:
		// Syncthing pushes FolderCompletion itself after a device connects.
		return eventEffect{hydrate: true}
	}
}

func (s *Session) applyFolderSummary(data json.RawMessage) eventEffect {
	var payload syncthing.FolderSummaryEvent
	if json.Unmarshal(data, &payload) != nil || payload.Summary == nil {
		return eventEffect{hydrate: true}
	}
	folder := s.folderRef(payload.Folder)
	if folder == nil {
		return eventEffect{hydrate: true}
	}
	s.patchedFolder(folder.ID, func(p *folderPatches) { p.summary++ })
	next := normalizeFolderStatus(*payload.Summary, folder.Status.Errors)
	// A summary computed during a scan can be logged after the StateChanged
	// that ended it; StateChanged and hydration own the state.
	next.State = folder.Status.State
	// The error list is not part of the summary.
	effect := eventEffect{hydrate: next.PullErrors != folder.Status.PullErrors}
	effect.changed = !sameFolderNumbers(folder.Status, next)
	folder.Status = next
	return effect
}

func (s *Session) applyStateChanged(data json.RawMessage) eventEffect {
	var payload syncthing.StateChangedEvent
	if json.Unmarshal(data, &payload) != nil || payload.To == "" {
		return eventEffect{hydrate: true}
	}
	folder := s.folderRef(payload.Folder)
	if folder == nil {
		return eventEffect{hydrate: true}
	}
	s.patchedFolder(folder.ID, func(p *folderPatches) { p.state++ })
	// Error text comes from the REST API.
	effect := eventEffect{hydrate: payload.To == "error" || payload.From == "error"}
	if next := boundedLabel(payload.To); folder.Status.State != next {
		folder.Status.State = next
		effect.changed = true
	}
	return effect
}

func (s *Session) applyFolderErrors(data json.RawMessage) eventEffect {
	var payload syncthing.FolderErrorsEvent
	// Truncation counts need the authoritative total.
	if json.Unmarshal(data, &payload) != nil || len(payload.Errors) > maxFolderErrors {
		return eventEffect{hydrate: true}
	}
	folder := s.folderRef(payload.Folder)
	if folder == nil || folder.Status.PullErrors > maxFolderErrors {
		return eventEffect{hydrate: true}
	}
	s.patchedFolder(folder.ID, func(p *folderPatches) { p.errors++ })
	next := normalizeFolderErrors(payload.Errors)
	changed := !slices.Equal(folder.Status.Errors, next)
	folder.Status.Errors = next
	return eventEffect{changed: changed}
}

func (s *Session) applyFolderCompletion(data json.RawMessage) eventEffect {
	var payload syncthing.FolderCompletionEvent
	if json.Unmarshal(data, &payload) != nil || !knownRemoteState(payload.RemoteState) {
		return eventEffect{}
	}
	key := sharingKey{boundedIdentifier(payload.Folder), boundedIdentifier(payload.Device)}
	s.storeSharing(key, payload.RemoteState)
	if s.sharingSeen == nil {
		s.sharingSeen = make(map[sharingKey]uint64)
	}
	s.sharingSeen[key]++ // a lookup that started earlier is now older
	folder := s.folderRef(payload.Folder)
	if folder == nil || folder.Paused {
		return eventEffect{}
	}
	var effect eventEffect
	for index := range folder.Devices {
		member := &folder.Devices[index]
		if member.ID == key.device && member.RemoteState != payload.RemoteState {
			member.RemoteState = payload.RemoteState
			effect.changed = true
		}
	}
	return effect
}

// folderRef points into the current state, so stateMu must be held.
func (s *Session) folderRef(folderID string) *Folder {
	id := boundedIdentifier(folderID)
	for index := range s.current.State.Folders {
		if s.current.State.Folders[index].ID == id {
			return &s.current.State.Folders[index]
		}
	}
	return nil
}

func sameFolderNumbers(a, b FolderStatus) bool {
	return a.State == b.State && a.Error == b.Error && a.PullErrors == b.PullErrors &&
		a.NeedTotalItems == b.NeedTotalItems && a.NeedBytes == b.NeedBytes &&
		a.GlobalFiles == b.GlobalFiles && a.GlobalBytes == b.GlobalBytes
}

// hydrationGate limits event-driven hydrations: the first request runs at once,
// later ones wait for the interval and collapse into one trailing hydration.
type hydrationGate struct {
	interval time.Duration
	last     time.Time
	pending  bool
}

func (g *hydrationGate) request() { g.pending = true }

func (g *hydrationGate) due(now time.Time) bool {
	return g.pending && (g.last.IsZero() || now.Sub(g.last) >= g.interval)
}

// done records any completed hydration, whatever triggered it.
func (g *hydrationGate) done(now time.Time) {
	g.last = now
	g.pending = false
}
