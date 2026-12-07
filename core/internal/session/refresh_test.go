package session

import (
	"context"
	"fmt"
	"net/http"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// gatedAPI lets a test stop a refresh in the middle of its reads. A request
// to a held path waits, after Syncthing has read what it will answer.
type gatedAPI struct {
	testAPI
	mu        sync.Mutex
	hold      map[string]chan struct{}
	holdOnce  bool // only the first request to a held path waits
	held      map[string]int
	calls     map[string]int
	fail      map[string]bool
	status    string // /rest/db/status answer, when set
	connected atomic.Bool
	events    []string // one batch per poll after the cursor poll
	polls     int
}

func newGatedAPI() *gatedAPI {
	api := &gatedAPI{hold: map[string]chan struct{}{}, held: map[string]int{},
		calls: map[string]int{}, fail: map[string]bool{}}
	api.connected.Store(true)
	return api
}

func (a *gatedAPI) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	path := r.URL.Path
	a.mu.Lock()
	a.calls[path]++
	status, connected := a.status, a.connected.Load()
	hold := a.hold[path]
	if hold != nil {
		a.held[path]++
		if a.holdOnce {
			delete(a.hold, path)
		}
	}
	a.mu.Unlock()
	if hold != nil {
		select {
		case <-hold:
		case <-r.Context().Done():
			return
		}
	}
	a.mu.Lock()
	fail := a.fail[path]
	a.mu.Unlock()
	switch {
	case fail:
		http.Error(w, "unavailable", http.StatusServiceUnavailable)
	case path == "/rest/db/status" && status != "":
		writeSessionJSON(w, status)
	case path == "/rest/system/connections":
		writeSessionJSON(w, fmt.Sprintf(`{"connections":{"REMOTE":{"connected":%v}}}`, connected))
	case path == "/rest/events":
		a.mu.Lock()
		a.polls++
		poll := a.polls
		a.mu.Unlock()
		switch {
		case poll == 1: // cursor
			writeSessionJSON(w, `[]`)
		case poll-2 < len(a.events):
			writeSessionJSON(w, a.events[poll-2])
		default:
			<-r.Context().Done()
		}
	default:
		a.testAPI.ServeHTTP(w, r)
	}
}

func (a *gatedAPI) set(update func()) {
	a.mu.Lock()
	defer a.mu.Unlock()
	update()
}

func (a *gatedAPI) count(counts map[string]int, path string) int {
	a.mu.Lock()
	defer a.mu.Unlock()
	return counts[path]
}

// heldRefresh starts a refresh and returns once it waits in the middle of its
// reads, after the folder status was read.
func heldRefresh(t *testing.T, s *Session, api *gatedAPI) (release func(), done chan PublishedSnapshot) {
	t.Helper()
	gate := make(chan struct{})
	before := api.count(api.held, "/rest/folder/errors")
	api.set(func() { api.hold["/rest/folder/errors"] = gate })
	done = make(chan PublishedSnapshot, 1)
	go func() {
		published, _ := s.Refresh(context.Background())
		done <- published
	}()
	waitFor(t, "the refresh to be reading", func() bool { return api.count(api.held, "/rest/folder/errors") > before })
	var once sync.Once
	return func() {
		once.Do(func() {
			api.set(func() { delete(api.hold, "/rest/folder/errors") })
			close(gate)
		})
	}, done
}

func stateChanged(to string) syncthing.Event {
	return syncthing.Event{Type: "StateChanged", Data: []byte(`{"folder":"folder","from":"idle","to":"` + to + `"}`)}
}

func currentFolder(t *testing.T, s *Session) Folder {
	t.Helper()
	folder := findFolder(s.Current().State.Folders, "folder")
	if folder == nil {
		t.Fatal("folder is missing")
	}
	return *folder
}

func TestEventAppliesWhileARefreshReads(t *testing.T) {
	api := newGatedAPI()
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	release, done := heldRefresh(t, s, api)
	defer release()
	applied := make(chan struct{})
	go func() {
		s.applyEvents([]syncthing.Event{stateChanged("syncing")})
		close(applied)
	}()
	select {
	case <-applied:
	case <-time.After(2 * time.Second):
		t.Fatal("an event waited for the refresh to finish reading")
	}
	if got := currentFolder(t, s).Status.State; got != "syncing" {
		t.Fatalf("state during the refresh = %s, want syncing", got)
	}
	release()
	if got := findFolder((<-done).State.Folders, "folder").Status.State; got != "syncing" {
		t.Fatalf("state after the refresh = %s: the refresh read idle earlier", got)
	}
}

// An event that arrives during the reads wins, but only for what it carries:
// the refresh still delivers everything else it read.
func TestRefreshKeepsOnlyTheFieldsAnEventCarried(t *testing.T) {
	read := `{"state":"scanning","needTotalItems":7,"globalFiles":9,"globalBytes":90}`
	cases := map[string]struct {
		event syncthing.Event
		check func(FolderStatus) bool
	}{
		"StateChanged carries the state": {stateChanged("syncing"), func(status FolderStatus) bool {
			return status.State == "syncing" && status.NeedTotalItems == 7 && status.GlobalFiles == 9
		}},
		"FolderSummary carries the numbers": {syncthing.Event{Type: "FolderSummary", Data: []byte(
			`{"folder":"folder","summary":{"state":"idle","needTotalItems":3,"globalFiles":5,"globalBytes":50}}`)},
			func(status FolderStatus) bool {
				return status.State == "scanning" && status.NeedTotalItems == 3 && status.GlobalFiles == 5
			}},
		"FolderErrors carries the error list": {syncthing.Event{Type: "FolderErrors", Data: []byte(
			`{"folder":"folder","errors":[{"path":"a.txt","error":"denied"}]}`)},
			func(status FolderStatus) bool {
				return status.State == "scanning" && status.NeedTotalItems == 7 &&
					len(status.Errors) == 1 && status.Errors[0].Path == "a.txt"
			}},
	}
	for name, c := range cases {
		t.Run(name, func(t *testing.T) {
			api := newGatedAPI()
			s := newTestSession(t, api, "inactive", "LOCAL-ID")
			if _, err := s.Refresh(context.Background()); err != nil {
				t.Fatal(err)
			}
			api.set(func() { api.status = read })
			release, done := heldRefresh(t, s, api)
			s.applyEvents([]syncthing.Event{c.event})
			release()
			if status := findFolder((<-done).State.Folders, "folder").Status; !c.check(status) {
				t.Fatalf("merged status = %#v", status)
			}
		})
	}
}

func TestFailedRefreshKeepsEventPatches(t *testing.T) {
	api := newGatedAPI()
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	release, done := heldRefresh(t, s, api)
	s.applyEvents([]syncthing.Event{stateChanged("syncing"), {Type: "FolderCompletion",
		Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"paused"}`)}})
	api.set(func() { api.fail["/rest/folder/errors"] = true })
	release()
	published := <-done
	if published.State.Connection.Phase != "error" {
		t.Fatalf("the refresh did not fail: %#v", published.State.Connection)
	}
	folder := findFolder(published.State.Folders, "folder")
	if folder.Status.State != "syncing" || remoteState(t, published, "folder", "REMOTE") != "paused" {
		t.Fatalf("after the failed refresh: %#v: the event patches were lost", folder)
	}
}

// An action must not wait for a refresh that is already reading, and the
// refresh that started earlier must not publish over the later one.
func TestLaterRefreshNeitherWaitsNorLoses(t *testing.T) {
	api := newGatedAPI()
	api.globalFiles.Store(1)
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	api.set(func() { api.holdOnce = true })
	release, earlier := heldRefresh(t, s, api) // has read 1 file
	defer release()
	api.globalFiles.Store(2)
	later := make(chan PublishedSnapshot, 1)
	go func() {
		published, _ := s.Refresh(context.Background())
		later <- published
	}()
	select {
	case published := <-later:
		if got := findFolder(published.State.Folders, "folder").Status.GlobalFiles; got != 2 {
			t.Fatalf("later refresh published %d files, want 2", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("a refresh waited for one that started earlier")
	}
	revision := s.Current().Revision
	release()
	if got := findFolder((<-earlier).State.Folders, "folder").Status.GlobalFiles; got != 2 {
		t.Fatalf("earlier refresh returned %d files, want the later state", got)
	}
	if current := s.Current(); current.Revision != revision ||
		findFolder(current.State.Folders, "folder").Status.GlobalFiles != 2 {
		t.Fatalf("the earlier refresh published over the later one: %#v", current.State.Folders)
	}
}

func TestTelemetryReadAfterTheRefreshReadConnectionsIsKept(t *testing.T) {
	api := newGatedAPI()
	api.connected.Store(false)
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	release, done := heldRefresh(t, s, api) // has read "disconnected"
	api.connected.Store(true)
	s.refreshDeviceTelemetry(context.Background())
	release()
	published := <-done
	for _, device := range published.State.Devices {
		if device.ID == "REMOTE" && !device.Connected {
			t.Fatal("the refresh published its older connection state over the telemetry")
		}
	}
	if published.State.Counts.ConnectedDevices != 1 {
		t.Fatalf("connected devices = %d, want 1", published.State.Counts.ConnectedDevices)
	}
}

// The event loop refreshes in the background: events that arrive during a
// refresh are applied at once, and they do not cause another refresh.
func TestEventLoopKeepsReadingEventsDuringARefresh(t *testing.T) {
	api := newGatedAPI()
	api.events = []string{
		`[{"id":1,"type":"ConfigSaved","data":{}}]`,
		`[{"id":2,"type":"StateChanged","data":{"folder":"folder","from":"idle","to":"scanning"}}]`,
		`[{"id":3,"type":"FolderSummary","data":{"folder":"folder","summary":{"state":"scanning","needTotalItems":4}}}]`,
	}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	s.hydrationInterval = 20 * time.Millisecond
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	refreshes := api.count(api.calls, "/rest/system/status")
	gate := make(chan struct{})
	api.set(func() { api.hold["/rest/folder/errors"] = gate })
	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	deadline := time.After(3 * time.Second)
	for patched := false; !patched; {
		select {
		case update := <-updates:
			status := findFolder(update.State.Folders, "folder").Status
			patched = status.State == "scanning" && status.NeedTotalItems == 4
		case <-deadline:
			t.Fatal("events were not applied while the refresh was reading")
		}
	}
	// The refresh that ConfigSaved started cannot have finished: it is held.
	waitFor(t, "the refresh to be reading", func() bool { return api.count(api.held, "/rest/folder/errors") == 1 })
	if s.bgFinished.Load() != 0 {
		t.Fatal("the refresh finished before it was released")
	}
	api.set(func() { delete(api.hold, "/rest/folder/errors") })
	close(gate)
	waitFor(t, "the refresh to finish", func() bool { return s.bgFinished.Load() != 0 })
	time.Sleep(10 * s.hydrationInterval)
	if got := api.count(api.calls, "/rest/system/status") - refreshes; got != 1 {
		t.Fatalf("%d refreshes for one ConfigSaved, want 1: overlapping events must not refresh again", got)
	}
	if status := currentFolder(t, s).Status; status.State != "scanning" || status.NeedTotalItems != 4 {
		t.Fatalf("status after the refresh = %#v: the events were lost", status)
	}
}
