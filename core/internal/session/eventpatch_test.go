package session

import (
	"context"
	"net/http"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

func patchTestSession() *Session {
	return &Session{current: PublishedSnapshot{Revision: 1, State: Snapshot{
		Identity: Identity{DeviceID: "LOCAL"},
		Folders: []Folder{{ID: "folder", Devices: []FolderDevice{{ID: "REMOTE", RemoteState: "unknown"}},
			Status: FolderStatus{State: "idle", Errors: []FolderError{}}}},
	}}}
}

func TestEventPatchesApplyPayloadsWithoutHydration(t *testing.T) {
	s := patchTestSession()
	events := []syncthing.Event{
		{Type: "FolderSummary", Data: []byte(`{"folder":"folder","summary":{"state":"syncing","needTotalItems":4,"needBytes":10,"globalFiles":7,"globalBytes":99}}`)},
		{Type: "FolderCompletion", Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"valid","completion":50}`)},
		{Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"syncing","to":"idle"}`)},
	}
	changed, hydrate := s.applyEventPatches(events, time.Now())
	if !changed || hydrate {
		t.Fatalf("changed=%v hydrate=%v", changed, hydrate)
	}
	current := s.Current()
	folder := current.State.Folders[0]
	if folder.Status.State != "idle" || folder.Status.NeedTotalItems != 4 ||
		folder.Status.GlobalFiles != 7 || folder.Devices[0].RemoteState != "valid" {
		t.Fatalf("unexpected patched folder: %#v", folder)
	}
	if current.State.Counts.SyncingFolders != 1 || current.Revision != 2 {
		t.Fatalf("counts/revision not updated: %#v rev=%d", current.State.Counts, current.Revision)
	}
	if entry, fresh := s.cachedRemoteSharing("folder", "REMOTE", time.Now()); !fresh || entry.state != "valid" {
		t.Fatal("FolderCompletion event did not refresh the sharing cache")
	}
	if changed, _ := s.applyEventPatches(events[2:], time.Now()); changed {
		t.Fatal("unchanged payload bumped the revision")
	}
}

func TestEventPatchesRequestHydrationWhenPayloadIsInsufficient(t *testing.T) {
	for name, event := range map[string]syncthing.Event{
		"empty state change":  {Type: "StateChanged", Data: []byte(`{}`)},
		"unknown folder":      {Type: "FolderSummary", Data: []byte(`{"folder":"other","summary":{"state":"idle"}}`)},
		"error transition":    {Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"idle","to":"error"}`)},
		"pull errors changed": {Type: "FolderSummary", Data: []byte(`{"folder":"folder","summary":{"state":"idle","pullErrors":2}}`)},
		"malformed summary":   {Type: "FolderSummary", Data: []byte(`not json`)},
	} {
		t.Run(name, func(t *testing.T) {
			if _, hydrate := patchTestSession().applyEventPatches([]syncthing.Event{event}, time.Now()); !hydrate {
				t.Fatal("insufficient payload did not request hydration")
			}
		})
	}
}

// A steady stream of status events must not translate into REST requests;
// Syncthing emits these continuously on large folders and every completion
// or status lookup costs seconds of CPU there.
func TestStatusEventStreamDoesNotQueryExpensiveEndpoints(t *testing.T) {
	previous := minHydrationInterval
	minHydrationInterval = 200 * time.Millisecond
	t.Cleanup(func() { minHydrationInterval = previous })

	api := &testAPI{}
	var statusCalls, completionCalls, eventCalls atomic.Int32
	var mu sync.Mutex
	batches := [][]string{
		{`{"id":1,"type":"FolderSummary","data":{"folder":"folder","summary":{"state":"syncing","needTotalItems":3}}}`},
		{`{"id":2,"type":"FolderCompletion","data":{"folder":"folder","device":"REMOTE","remoteState":"paused"}}`},
		{`{"id":3,"type":"StateChanged","data":{"folder":"folder","from":"idle","to":"scanning"}}`},
		{`{"id":4,"type":"FolderScanProgress","data":{"folder":"folder"}}`},
		{`{"id":5,"type":"LocalIndexUpdated","data":{"folder":"folder","filenames":[]}}`},
	}
	for id := 6; id < 16; id++ { // a burst of structural events
		batches = append(batches, []string{`{"id":` + strconv.Itoa(id) + `,"type":"ConfigSaved","data":{}}`})
	}
	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/db/status":
			statusCalls.Add(1)
		case "/rest/db/completion":
			completionCalls.Add(1)
			writeSessionJSON(w, `{"remoteState":"valid"}`)
			return
		case "/rest/events":
			call := int(eventCalls.Add(1))
			mu.Lock()
			defer mu.Unlock()
			if call == 1 { // cursor initialization
				writeSessionJSON(w, `[]`)
				return
			}
			if call-2 < len(batches) {
				writeSessionJSON(w, "["+batches[call-2][0]+"]")
				return
			}
			waitContext(r.Context(), 50*time.Millisecond)
			writeSessionJSON(w, `[]`)
			return
		}
		api.ServeHTTP(w, r)
	})
	s := newTestSession(t, handler, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	baseStatus, baseCompletion := statusCalls.Load(), completionCalls.Load()

	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	deadline := time.After(3 * time.Second)
	sawPatched := false
	for !sawPatched {
		select {
		case update := <-updates:
			folder := update.State.Folders[0]
			sawPatched = folder.Status.State == "scanning" &&
				folder.Status.NeedTotalItems == 3 && folder.Devices[0].RemoteState == "paused"
		case <-deadline:
			t.Fatal("status events were not patched into published state")
		}
	}
	if statusCalls.Load() != baseStatus || completionCalls.Load() != baseCompletion {
		t.Fatalf("status events queried REST: status=%d completion=%d",
			statusCalls.Load()-baseStatus, completionCalls.Load()-baseCompletion)
	}
	// Let the ConfigSaved burst drain plus one trailing hydration window.
	for int(eventCalls.Load()) < len(batches)+2 {
		select {
		case <-updates:
		case <-time.After(3 * time.Second):
			t.Fatal("event batches were not consumed")
		}
	}
	waitContext(context.Background(), 2*minHydrationInterval)
	if hydrations := statusCalls.Load() - baseStatus; hydrations < 1 || hydrations > 3 {
		t.Fatalf("10 structural batches caused %d hydrations, want coalesced 1..3", hydrations)
	}
}
