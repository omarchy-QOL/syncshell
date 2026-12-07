package session

import (
	"context"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

type sharingFolder struct {
	id     string
	peers  []string
	paused bool
	files  int
}

// sharingAPI is a Syncthing whose folders, peers and completion answers a
// test controls. A lookup of a held folder waits until the test releases it,
// the way a large folder's lookup takes seconds.
type sharingAPI struct {
	testAPI
	mu      sync.Mutex
	folders []sharingFolder
	offline map[string]bool
	answer  func(folder, device string) string // "" answers with an error
	hold    map[string]chan struct{}
	asked   []string
	running int
	peak    int
}

func (a *sharingAPI) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	switch r.URL.Path {
	case "/rest/config/devices", "/rest/system/connections":
		a.mu.Lock()
		devices := []string{`{"deviceID":"LOCAL-ID"}`}
		var connections []string
		seen := map[string]bool{}
		for _, folder := range a.folders {
			for _, peer := range folder.peers {
				if seen[peer] {
					continue
				}
				seen[peer] = true
				devices = append(devices, fmt.Sprintf(`{"deviceID":%q}`, peer))
				connections = append(connections, fmt.Sprintf(`%q:{"connected":%v}`, peer, !a.offline[peer]))
			}
		}
		a.mu.Unlock()
		if r.URL.Path == "/rest/config/devices" {
			writeSessionJSON(w, "["+strings.Join(devices, ",")+"]")
		} else {
			writeSessionJSON(w, `{"connections":{`+strings.Join(connections, ",")+`}}`)
		}
	case "/rest/config/folders":
		a.mu.Lock()
		folders := make([]string, 0, len(a.folders))
		for _, folder := range a.folders {
			devices := []string{`{"deviceID":"LOCAL-ID"}`}
			for _, peer := range folder.peers {
				devices = append(devices, fmt.Sprintf(`{"deviceID":%q}`, peer))
			}
			folders = append(folders, fmt.Sprintf(`{"id":%q,"path":"/tmp/%s","paused":%v,"devices":[%s]}`,
				folder.id, folder.id, folder.paused, strings.Join(devices, ",")))
		}
		a.mu.Unlock()
		writeSessionJSON(w, "["+strings.Join(folders, ",")+"]")
	case "/rest/db/status":
		a.mu.Lock()
		files := 0
		for _, folder := range a.folders {
			if folder.id == query.Get("folder") {
				files = folder.files
			}
		}
		a.mu.Unlock()
		writeSessionJSON(w, fmt.Sprintf(`{"state":"idle","globalFiles":%d}`, files))
	case "/rest/db/completion":
		folder, device := query.Get("folder"), query.Get("device")
		a.mu.Lock()
		a.asked = append(a.asked, folder+"/"+device)
		if a.running++; a.running > a.peak {
			a.peak = a.running
		}
		state := "valid" // what Syncthing knows when the lookup starts
		if a.answer != nil {
			state = a.answer(folder, device)
		}
		hold := a.hold[folder]
		a.mu.Unlock()
		if hold != nil {
			select {
			case <-hold:
			case <-r.Context().Done():
			}
		}
		a.mu.Lock()
		a.running--
		a.mu.Unlock()
		if state == "" {
			http.Error(w, "unavailable", http.StatusServiceUnavailable)
			return
		}
		writeSessionJSON(w, fmt.Sprintf(`{"remoteState":%q}`, state))
	default:
		a.testAPI.ServeHTTP(w, r)
	}
}

func (a *sharingAPI) lookups() []string {
	a.mu.Lock()
	defer a.mu.Unlock()
	return slices.Clone(a.asked)
}

func (a *sharingAPI) change(update func()) {
	a.mu.Lock()
	defer a.mu.Unlock()
	update()
}

// refreshAndLoad is a refresh followed by every queued lookup, as a one-shot
// command runs them.
func refreshAndLoad(t *testing.T, s *Session) PublishedSnapshot {
	t.Helper()
	if snapshot, err := s.Refresh(context.Background()); err != nil || !snapshot.State.Connection.Fresh {
		t.Fatalf("sharing failed the local snapshot: %v", err)
	}
	s.LoadSharing(context.Background(), nil)
	return s.Current()
}

func remoteState(t *testing.T, published PublishedSnapshot, folderID, deviceID string) string {
	t.Helper()
	if folder := findFolder(published.State.Folders, folderID); folder != nil {
		for _, member := range folder.Devices {
			if member.ID == deviceID {
				return member.RemoteState
			}
		}
	}
	return "absent"
}

func waitFor(t *testing.T, what string, reached func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for !reached() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(2 * time.Millisecond)
	}
}

func TestRemoteSharingStatesLoadAndRecover(t *testing.T) {
	api := &sharingAPI{}
	for _, id := range []string{"valid", "paused", "notSharing", "unknown", "unexpected"} {
		api.folders = append(api.folders, sharingFolder{id: id, peers: []string{"REMOTE"}})
	}
	api.answer = func(folder, _ string) string { return folder }
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	check := func(want func(folder string) string) {
		t.Helper()
		s.resetSharing()
		published := refreshAndLoad(t, s)
		for _, folder := range published.State.Folders {
			if got := remoteState(t, published, folder.ID, "REMOTE"); got != want(folder.ID) {
				t.Errorf("%s remote state = %s, want %s", folder.ID, got, want(folder.ID))
			}
		}
	}
	check(func(folder string) string {
		if folder == "unexpected" {
			return "unknown"
		}
		return folder
	})
	api.change(func() { api.answer = func(string, string) string { return "" } })
	check(func(string) string { return "unknown" })
	api.change(func() { api.answer = nil })
	check(func(string) string { return "valid" })
}

func TestRemoteSharingSkipsUnavailablePeersAndBoundsConcurrency(t *testing.T) {
	api := &sharingAPI{offline: map[string]bool{"OFFLINE": true}}
	for i := 0; i < 20; i++ {
		api.folders = append(api.folders,
			sharingFolder{id: fmt.Sprintf("folder-%d", i), peers: []string{"REMOTE", "OFFLINE"}})
	}
	api.folders = append(api.folders, sharingFolder{id: "local-paused", peers: []string{"REMOTE"}, paused: true})
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	published := refreshAndLoad(t, s)
	if lookups := api.lookups(); len(lookups) != 20 || api.peak > sharingWorkers {
		t.Fatalf("lookups=%d concurrent=%d", len(lookups), api.peak)
	}
	for _, lookup := range api.lookups() {
		if !strings.HasSuffix(lookup, "/REMOTE") || strings.HasPrefix(lookup, "local-paused/") {
			t.Errorf("looked up a paused or disconnected target: %s", lookup)
		}
	}
	for _, folder := range published.State.Folders {
		want := "valid"
		if folder.Paused {
			want = "unknown"
		}
		if got := remoteState(t, published, folder.ID, "REMOTE"); got != want {
			t.Errorf("%s/REMOTE state=%s want=%s", folder.ID, got, want)
		}
		if got := remoteState(t, published, folder.ID, "OFFLINE"); folder.ID != "local-paused" && got != "unknown" {
			t.Errorf("%s/OFFLINE state=%s want=unknown", folder.ID, got)
		}
	}
}

func TestCancelledSharingLookupLeavesUnknownAndIsAskedAgain(t *testing.T) {
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}},
		hold: map[string]chan struct{}{"folder": make(chan struct{})}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Millisecond)
	defer cancel()
	started := time.Now()
	s.LoadSharing(ctx, nil)
	if time.Since(started) > time.Second || remoteState(t, s.Current(), "folder", "REMOTE") != "unknown" {
		t.Fatal("cancelled lookup blocked or falsely confirmed sharing")
	}
	api.change(func() { api.hold = nil })
	if got := remoteState(t, refreshAndLoad(t, s), "folder", "REMOTE"); got != "valid" || len(api.lookups()) != 2 {
		t.Fatalf("after the failed lookup: state=%s lookups=%d, want valid and 2", got, len(api.lookups()))
	}
}

// A lookup that does not answer within its own budget is not asked again on
// every refresh; Syncthing's events fill the pair in.
func TestSharingLookupThatNeverAnswersIsNotAskedAgain(t *testing.T) {
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}},
		hold: map[string]chan struct{}{"folder": make(chan struct{})}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	s.sharingLookupTimeout = 30 * time.Millisecond
	for round := 0; round < 3; round++ {
		if got := remoteState(t, refreshAndLoad(t, s), "folder", "REMOTE"); got != "unknown" {
			t.Fatalf("state = %s, want unknown", got)
		}
	}
	if lookups := len(api.lookups()); lookups != 1 {
		t.Fatalf("%d lookups in 3 refreshes, want 1", lookups)
	}
	s.applyEvents([]syncthing.Event{{Type: "FolderCompletion",
		Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"valid"}`)}})
	if got := remoteState(t, s.Current(), "folder", "REMOTE"); got != "valid" {
		t.Fatalf("state after the event = %s, want valid", got)
	}
}

func TestSharingEventsAreSubscribed(t *testing.T) {
	for _, kind := range []string{"ClusterConfigReceived", "FolderCompletion"} {
		if !slices.Contains(eventTypes, kind) {
			t.Errorf("%s is not subscribed", kind)
		}
	}
}

func TestRemoteSharingIsAskedOncePerPairAndThenFollowsEvents(t *testing.T) {
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	check := func(step, want string, lookups int) {
		t.Helper()
		got := remoteState(t, refreshAndLoad(t, s), "folder", "REMOTE")
		if got != want || len(api.lookups()) != lookups {
			t.Fatalf("%s: state=%s lookups=%d, want %s and %d", step, got, len(api.lookups()), want, lookups)
		}
	}
	completion := func(state string) {
		s.applyEvents([]syncthing.Event{{Type: "FolderCompletion",
			Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"` + state + `"}`)}})
	}
	check("first load", "valid", 1)
	check("later refresh", "valid", 1)
	completion("notSharing")
	check("event survives a refresh", "notSharing", 1)
	api.change(func() { api.offline = map[string]bool{"REMOTE": true} })
	check("offline device", "unknown", 1)
	api.change(func() { api.offline = nil })
	check("reconnect waits for Syncthing's event", "unknown", 1)
	completion("valid")
	check("event after reconnect", "valid", 1)
	// Syncthing changes this state only on the remote's cluster config.
	s.applyEvents([]syncthing.Event{{Type: "ConfigSaved"}})
	check("local config change", "valid", 1)
	if result := s.refreshAfterMutation(context.Background()); !result.OK || len(api.lookups()) != 1 {
		t.Fatalf("own action: ok=%v lookups=%d, want no new lookup", result.OK, len(api.lookups()))
	}
	s.resetSharing() // events may have been missed
	if got := remoteState(t, s.Current(), "folder", "REMOTE"); got != "valid" {
		t.Fatalf("published state changed before the next refresh: %s", got)
	}
	check("after missed events", "valid", 2)
}

func TestReturningPairIsAskedAgain(t *testing.T) {
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	check := func(step, want string, lookups int) {
		t.Helper()
		got := remoteState(t, refreshAndLoad(t, s), "folder", "REMOTE")
		if got != want || len(api.lookups()) != lookups {
			t.Fatalf("%s: state=%s lookups=%d, want %s and %d", step, got, len(api.lookups()), want, lookups)
		}
	}
	check("first load", "valid", 1)
	api.change(func() { api.folders[0].peers = nil })
	check("unshared", "absent", 1)
	api.change(func() { api.folders[0].peers = []string{"REMOTE"} })
	check("shared again", "valid", 2) // Syncthing does not announce this
	api.change(func() { api.folders[0].paused = true })
	check("folder paused", "unknown", 2)
	api.change(func() { api.folders[0].paused = false })
	check("folder resumed", "valid", 3) // nor a change made while it was paused
}

// A large folder whose lookups take seconds must neither keep other folders
// from being asked nor hold up a refresh (omarchy-QOL/syncshell#142).
func TestSlowFolderDelaysNeitherOtherFoldersNorRefresh(t *testing.T) {
	release := make(chan struct{})
	api := &sharingAPI{folders: []sharingFolder{
		{id: "a-big", peers: []string{"P1", "P2", "P3", "P4", "P5"}, files: 960000},
		{id: "b-quiet", peers: []string{"P1"}, files: 300},
	}, hold: map[string]chan struct{}{"a-big": release}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	loaded := make(chan struct{})
	go func() {
		defer close(loaded)
		s.LoadSharing(context.Background(), nil)
	}()
	// Five slow pairs sort before the quiet one; only asking small folders
	// first lets it through the four workers.
	waitFor(t, "the quiet folder's answer", func() bool {
		return remoteState(t, s.Current(), "b-quiet", "P1") == "valid"
	})
	waitFor(t, "every worker waiting on the large folder", func() bool { return len(api.lookups()) == 5 })
	// Refreshes and actions go on while Syncthing still works on the lookups.
	refreshed := make(chan PublishedSnapshot, 1)
	go func() {
		published, _ := s.Refresh(context.Background())
		refreshed <- published
	}()
	select {
	case published := <-refreshed:
		if got := remoteState(t, published, "b-quiet", "P1"); got != "valid" {
			t.Errorf("refresh during the lookups lost the quiet folder's state: %s", got)
		}
		if got := remoteState(t, published, "a-big", "P1"); got != "unknown" {
			t.Errorf("large folder state before its answer = %s", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("a refresh waited for the sharing lookups")
	}
	close(release)
	<-loaded
	for _, peer := range []string{"P1", "P2", "P3", "P4", "P5"} {
		if got := remoteState(t, s.Current(), "a-big", peer); got != "valid" {
			t.Errorf("a-big/%s = %s: a slow answer must be used, not dropped", peer, got)
		}
	}
	if lookups := api.lookups(); len(lookups) != 6 {
		t.Errorf("lookups = %v, want each pair asked once", lookups)
	}
}

func TestSharingAnswerOlderThanAnEventIsDropped(t *testing.T) {
	release := make(chan struct{})
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}},
		hold: map[string]chan struct{}{"folder": release}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	loaded := make(chan struct{})
	go func() {
		defer close(loaded)
		s.LoadSharing(context.Background(), nil)
	}()
	waitFor(t, "the lookup to start", func() bool { return len(api.lookups()) == 1 })
	s.applyEvents([]syncthing.Event{{Type: "FolderCompletion",
		Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"paused"}`)}})
	close(release) // answers "valid", read before the remote paused the folder
	<-loaded
	if got := remoteState(t, s.Current(), "folder", "REMOTE"); got != "paused" {
		t.Fatalf("state = %s: the older lookup answer replaced the event", got)
	}
}

func TestSharingAnswerFromBeforeAResetIsDropped(t *testing.T) {
	first, second := make(chan struct{}), make(chan struct{})
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}},
		hold: map[string]chan struct{}{"folder": first}}
	s := newTestSession(t, api, "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	loaded := make(chan struct{})
	go func() {
		defer close(loaded)
		s.LoadSharing(context.Background(), nil)
	}()
	waitFor(t, "the lookup to start", func() bool { return len(api.lookups()) == 1 })
	s.resetSharing() // events were missed while that lookup ran
	api.change(func() {
		api.answer = func(string, string) string { return "notSharing" }
		api.hold = map[string]chan struct{}{"folder": second}
	})
	if _, err := s.Refresh(context.Background()); err != nil { // asks the pair again
		t.Fatal(err)
	}
	close(first) // answers "valid", read before the reset
	waitFor(t, "the second lookup to start", func() bool { return len(api.lookups()) == 2 })
	if got := remoteState(t, s.Current(), "folder", "REMOTE"); got != "unknown" {
		t.Fatalf("state = %s: an answer from before the reset was used", got)
	}
	close(second)
	<-loaded
	if got := remoteState(t, s.Current(), "folder", "REMOTE"); got != "notSharing" {
		t.Fatalf("state after the reset = %s, want notSharing", got)
	}
}

func TestStreamPublishesSharingAnswers(t *testing.T) {
	api := &sharingAPI{folders: []sharingFolder{{id: "folder", peers: []string{"REMOTE"}}}}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/rest/events" {
			if r.URL.Query().Get("timeout") != "0" {
				<-r.Context().Done()
				return
			}
			writeSessionJSON(w, `[]`)
			return
		}
		api.ServeHTTP(w, r)
	}), "inactive", "LOCAL-ID")
	if published, err := s.Refresh(context.Background()); err != nil ||
		remoteState(t, published, "folder", "REMOTE") != "unknown" {
		t.Fatalf("a refresh must not wait for sharing: %v", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	deadline := time.After(3 * time.Second)
	for {
		select {
		case update := <-updates:
			if remoteState(t, update, "folder", "REMOTE") == "valid" {
				return
			}
		case <-deadline:
			t.Fatal("the looked-up state was not published")
		}
	}
}

func TestEmitLatestKeepsTheNewerSnapshot(t *testing.T) {
	updates := make(chan PublishedSnapshot, 1)
	emitLatest(updates, PublishedSnapshot{Revision: 5})
	emitLatest(updates, PublishedSnapshot{Revision: 4}) // a slower goroutine
	if got := (<-updates).Revision; got != 5 {
		t.Fatalf("waiting snapshot has revision %d, want 5", got)
	}
	emitLatest(updates, PublishedSnapshot{Revision: 6})
	emitLatest(updates, PublishedSnapshot{Revision: 7})
	if got := (<-updates).Revision; got != 7 {
		t.Fatalf("waiting snapshot has revision %d, want 7", got)
	}
}
