package session

import (
	"context"
	"net/http"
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

func TestApplyEventsPatchesPayloadsWithoutHydration(t *testing.T) {
	s := patchTestSession()
	events := []syncthing.Event{
		{Type: "FolderSummary", Data: []byte(`{"folder":"folder","summary":{"state":"syncing","needTotalItems":4,"needBytes":10,"globalFiles":7,"globalBytes":99}}`)},
		{Type: "FolderCompletion", Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"valid","completion":50}`)},
		{Type: "FolderErrors", Data: []byte(`{"folder":"folder","errors":[{"path":"b","error":"x"},{"path":"a","error":"y"}]}`)},
		{Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"syncing","to":"idle"}`)},
	}
	if effect := s.applyEvents(events); effect != (eventEffect{changed: true}) {
		t.Fatalf("effect = %+v", effect)
	}
	current := s.Current()
	folder := current.State.Folders[0]
	if folder.Status.State != "idle" || folder.Status.NeedTotalItems != 4 ||
		folder.Status.GlobalFiles != 7 || folder.Devices[0].RemoteState != "valid" {
		t.Fatalf("unexpected patched folder: %#v", folder)
	}
	if errors := folder.Status.Errors; len(errors) != 2 || errors[0].Path != "a" {
		t.Fatalf("errors were not patched in order: %#v", errors)
	}
	if current.State.Counts.SyncingFolders != 1 || current.State.Counts.FolderProblems != 1 ||
		current.Revision != 2 {
		t.Fatalf("counts/revision not updated: %#v rev=%d", current.State.Counts, current.Revision)
	}
	if s.sharing[sharingKey{"folder", "REMOTE"}] != "valid" {
		t.Fatal("FolderCompletion did not record the sharing state")
	}
	if effect := s.applyEvents(events[2:]); effect.changed || s.Current().Revision != 2 {
		t.Fatal("unchanged payload bumped the revision")
	}
}

func TestApplyEventsDecisions(t *testing.T) {
	hydrate := eventEffect{hydrate: true}
	for name, test := range map[string]struct {
		event syncthing.Event
		want  eventEffect
	}{
		"activity only":       {syncthing.Event{Type: "LocalIndexUpdated", Data: []byte(`{"folder":"folder"}`)}, eventEffect{}},
		"config saved":        {syncthing.Event{Type: "ConfigSaved"}, eventEffect{hydrate: true}},
		"cluster config":      {syncthing.Event{Type: "ClusterConfigReceived"}, hydrate},
		"device connected":    {syncthing.Event{Type: "DeviceConnected"}, hydrate},
		"empty state change":  {syncthing.Event{Type: "StateChanged", Data: []byte(`{}`)}, hydrate},
		"unknown folder":      {syncthing.Event{Type: "FolderSummary", Data: []byte(`{"folder":"other","summary":{"state":"idle"}}`)}, hydrate},
		"malformed summary":   {syncthing.Event{Type: "FolderSummary", Data: []byte(`not json`)}, hydrate},
		"unknown completion":  {syncthing.Event{Type: "FolderCompletion", Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"unknown"}`)}, eventEffect{}},
		"error transition":    {syncthing.Event{Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"idle","to":"error"}`)}, eventEffect{changed: true, hydrate: true}},
		"pull errors changed": {syncthing.Event{Type: "FolderSummary", Data: []byte(`{"folder":"folder","summary":{"state":"idle","pullErrors":2}}`)}, eventEffect{changed: true, hydrate: true}},
	} {
		t.Run(name, func(t *testing.T) {
			if got := patchTestSession().applyEvents([]syncthing.Event{test.event}); got != test.want {
				t.Fatalf("effect = %+v, want %+v", got, test.want)
			}
		})
	}
}

// An action's refresh reads Syncthing first and publishes later. An event
// applied in between is newer and must survive.
func TestEventDuringRefreshIsNotOverwritten(t *testing.T) {
	api := &testAPI{}
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	var hold atomic.Bool
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if hold.Load() && r.URL.Path == "/rest/db/status" {
			once.Do(func() { close(entered) })
			<-release
		}
		api.ServeHTTP(w, r)
	}), "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	hold.Store(true)
	refreshed, applied := make(chan struct{}), make(chan struct{})
	go func() {
		defer close(refreshed)
		_, _ = s.Refresh(context.Background())
	}()
	<-entered
	go func() {
		defer close(applied)
		s.applyEvents([]syncthing.Event{{Type: "StateChanged",
			Data: []byte(`{"folder":"folder","from":"idle","to":"syncing"}`)}})
	}()
	// Without the lock the event applies at once; with it, it waits.
	select {
	case <-applied:
	case <-time.After(100 * time.Millisecond):
	}
	close(release)
	<-refreshed
	<-applied
	if got := s.Current().State.Folders[0].Status.State; got != "syncing" {
		t.Fatalf("state = %q, the newer event was overwritten", got)
	}
}

// Syncthing reads the folder state for a summary before logging it, so a
// summary from a scan can arrive after the StateChanged that ended the scan.
func TestLateFolderSummaryDoesNotRestoreState(t *testing.T) {
	s := patchTestSession()
	s.current.State.Folders[0].Status.State = "scanning"
	s.applyEvents([]syncthing.Event{
		{Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"scanning","to":"idle"}`)},
		{Type: "FolderSummary", Data: []byte(`{"folder":"folder","summary":{"state":"scanning","globalFiles":3}}`)},
	})
	folder := s.Current().State.Folders[0]
	if folder.Status.State != "idle" || folder.Status.GlobalFiles != 3 {
		t.Fatalf("state=%q globalFiles=%d, want idle and 3", folder.Status.State, folder.Status.GlobalFiles)
	}
}

func TestActivityDuringRefreshIsNotReverted(t *testing.T) {
	api := &testAPI{}
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	var hold atomic.Bool
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if hold.Load() && r.URL.Path == "/rest/db/status" {
			once.Do(func() { close(entered) })
			<-release
		}
		api.ServeHTTP(w, r)
	}), "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	hold.Store(true)
	refreshed := make(chan struct{})
	go func() {
		defer close(refreshed)
		_, _ = s.Refresh(context.Background())
	}()
	<-entered
	now := time.Now()
	s.activityMu.Lock()
	s.storeActivity("folder", "report.pdf", "syncing", "", now)
	s.activityMu.Unlock()
	s.publishActivity(false, now)
	close(release)
	<-refreshed
	if current := s.Current().State.Activity.Current; current == nil || current.Path != "report.pdf" {
		t.Fatalf("activity after refresh = %#v, want report.pdf", current)
	}
}

func TestHydrationGate(t *testing.T) {
	start := time.Unix(1000, 0)
	type step struct {
		at      time.Duration
		request bool
		done    bool // another trigger hydrated, e.g. the periodic reconcile
		want    bool
	}
	for name, steps := range map[string][]step{
		"idle never runs":            {{at: 0}, {at: time.Hour}},
		"first request runs at once": {{at: 0, request: true, want: true}, {at: time.Minute}},
		"burst collapses into one trailing run": {
			{at: 0, request: true, want: true},
			{at: time.Second, request: true}, {at: 2 * time.Second, request: true},
			{at: 4999 * time.Millisecond},
			{at: 5 * time.Second, want: true}, {at: time.Minute}},
		"quiet period runs at once again": {
			{at: 0, request: true, want: true}, {at: 10 * time.Second, request: true, want: true}},
		"other hydration satisfies the request": {
			{at: 0, request: true, want: true}, {at: time.Second, request: true},
			{at: 2 * time.Second, done: true}, {at: time.Minute}},
	} {
		t.Run(name, func(t *testing.T) {
			gate := hydrationGate{interval: 5 * time.Second}
			for i, step := range steps {
				now := start.Add(step.at)
				if step.request {
					gate.request()
				}
				if step.done {
					gate.done(now)
				}
				if got := gate.due(now); got != step.want {
					t.Fatalf("step %d: due = %v, want %v", i, got, step.want)
				}
				if step.want {
					gate.done(now)
				}
			}
		})
	}
}

// Syncthing emits status events continuously on large folders and every
// status or completion lookup costs seconds of CPU there.
func TestStatusEventStreamDoesNotQueryExpensiveEndpoints(t *testing.T) {
	api := &testAPI{}
	var expensive, eventCalls atomic.Int32
	batches := []string{
		`[{"id":1,"type":"FolderSummary","data":{"folder":"folder","summary":{"state":"syncing","needTotalItems":3}}}]`,
		`[{"id":2,"type":"FolderCompletion","data":{"folder":"folder","device":"REMOTE","remoteState":"paused"}}]`,
		`[{"id":3,"type":"LocalIndexUpdated","data":{"folder":"folder","filenames":[]}}]`,
		`[{"id":4,"type":"StateChanged","data":{"folder":"folder","from":"syncing","to":"scanning"}}]`,
	}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/db/completion":
			expensive.Add(1)
			writeSessionJSON(w, `{"remoteState":"valid"}`)
			return
		case "/rest/db/status", "/rest/folder/errors":
			expensive.Add(1)
		case "/rest/events":
			switch call := int(eventCalls.Add(1)); {
			case call == 1: // cursor initialization
				writeSessionJSON(w, `[]`)
			case call-2 < len(batches):
				writeSessionJSON(w, batches[call-2])
			default:
				<-r.Context().Done()
			}
			return
		}
		api.ServeHTTP(w, r)
	}), "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	s.LoadSharing(context.Background(), nil) // the first load asks once
	base := expensive.Load()
	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	deadline := time.After(3 * time.Second)
	for {
		select {
		case update := <-updates:
			folder := update.State.Folders[0]
			if folder.Status.State != "scanning" {
				continue
			}
			if folder.Status.NeedTotalItems != 3 || folder.Devices[0].RemoteState != "paused" {
				t.Fatalf("status events were not patched: %#v", folder)
			}
			if got := expensive.Load() - base; got != 0 {
				t.Fatalf("status events caused %d expensive requests", got)
			}
			return
		case <-deadline:
			t.Fatal("status events were not published")
		}
	}
}
