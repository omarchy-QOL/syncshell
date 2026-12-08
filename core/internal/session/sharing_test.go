package session

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

func refreshAndLoad(t *testing.T, s *Session) PublishedSnapshot {
	t.Helper()
	snapshot, err := s.Refresh(context.Background())
	if err != nil || !snapshot.State.Connection.Fresh {
		t.Fatalf("refresh failed: %v", err)
	}
	s.LoadSharing(context.Background())
	return s.Current()
}

func remoteStateOf(published PublishedSnapshot, folderID, deviceID string) string {
	if folder := findFolder(published.State.Folders, folderID); folder != nil {
		for _, member := range folder.Devices {
			if member.ID == deviceID {
				return member.RemoteState
			}
		}
	}
	return "absent"
}

func waitForSharing(t *testing.T, what string, reached func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for !reached() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func TestRemoteSharingStatesHydrateAndRecover(t *testing.T) {
	api := &testAPI{}
	var fail, accepted atomic.Bool
	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/config/folders":
			folders := []syncthing.Folder{}
			for _, id := range []string{"valid", "paused", "notSharing", "unknown", "unexpected"} {
				folders = append(folders, syncthing.Folder{ID: id,
					Devices: []syncthing.FolderDevice{syncthing.NewFolderDevice("REMOTE")}})
			}
			_ = json.NewEncoder(w).Encode(folders)
			return
		case "/rest/db/completion":
			if fail.Load() {
				http.Error(w, "unavailable", http.StatusServiceUnavailable)
				return
			}
			state := r.URL.Query().Get("folder")
			if accepted.Load() {
				state = "valid"
			}
			_ = json.NewEncoder(w).Encode(syncthing.FolderCompletion{RemoteState: state})
			return
		}
		api.ServeHTTP(w, r)
	})
	s := newTestSession(t, handler, "inactive", "LOCAL-ID")
	check := func(allUnknown, allValid bool) {
		t.Helper()
		s.resetSharing()
		snapshot := refreshAndLoad(t, s)
		for _, folder := range snapshot.State.Folders {
			want := folder.ID
			if allUnknown || want == "unexpected" {
				want = "unknown"
			}
			if allValid {
				want = "valid"
			}
			if got := folder.Devices[0].RemoteState; got != want {
				t.Errorf("%s remote state = %s, want %s", folder.ID, got, want)
			}
		}
	}
	check(false, false)
	fail.Store(true)
	check(true, false)
	fail.Store(false)
	accepted.Store(true)
	check(false, true)
}

func TestRemoteSharingSkipsUnavailablePeersAndBoundsConcurrency(t *testing.T) {
	var requests, running, maximum atomic.Int32
	api := &testAPI{}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/config/devices":
			writeSessionJSON(w, `[{"deviceID":"LOCAL-ID"},{"deviceID":"REMOTE"},{"deviceID":"OFFLINE"},{"deviceID":"PAUSED","paused":true}]`)
		case "/rest/system/connections":
			writeSessionJSON(w, `{"connections":{"LOCAL-ID":{"connected":true},"REMOTE":{"connected":true},"PAUSED":{"connected":true}}}`)
		case "/rest/config/folders":
			var folders []syncthing.Folder
			devs := []syncthing.FolderDevice{
				syncthing.NewFolderDevice("LOCAL-ID"), syncthing.NewFolderDevice("REMOTE"),
				syncthing.NewFolderDevice("OFFLINE"), syncthing.NewFolderDevice("PAUSED"),
			}
			for i := range 20 {
				folders = append(folders, syncthing.Folder{ID: fmt.Sprintf("folder-%d", i), Devices: devs})
			}
			folders = append(folders, syncthing.Folder{ID: "local-paused", Paused: true, Devices: devs})
			_ = json.NewEncoder(w).Encode(folders)
		case "/rest/db/completion":
			requests.Add(1)
			cur := running.Add(1)
			defer running.Add(-1)
			for prev := maximum.Load(); cur > prev; prev = maximum.Load() {
				if maximum.CompareAndSwap(prev, cur) {
					break
				}
			}
			if r.URL.Query().Get("device") != "REMOTE" || r.URL.Query().Get("folder") == "local-paused" {
				t.Error("queried a local, paused or disconnected target")
			}
			time.Sleep(time.Millisecond)
			writeSessionJSON(w, `{"remoteState":"valid"}`)
		default:
			api.ServeHTTP(w, r)
		}
	}), "inactive", "LOCAL-ID")
	published := refreshAndLoad(t, s)
	if requests.Load() != 20 || maximum.Load() > sharingWorkers {
		t.Fatalf("requests=%d concurrent=%d", requests.Load(), maximum.Load())
	}
	for _, folder := range published.State.Folders {
		want := "valid"
		if folder.Paused {
			want = "unknown"
		}
		if got := remoteStateOf(published, folder.ID, "REMOTE"); got != want {
			t.Errorf("%s/REMOTE state=%s want=%s", folder.ID, got, want)
		}
	}
}

func TestSharingEventsAreSubscribed(t *testing.T) {
	for _, kind := range []string{"ClusterConfigReceived", "FolderCompletion"} {
		if !slices.Contains(eventTypes, kind) {
			t.Errorf("%s is not subscribed", kind)
		}
	}
}

func TestRemoteSharingIsQueriedOnceAndFollowsEventsAndChanges(t *testing.T) {
	var completions atomic.Int32
	var offline, unshared, paused atomic.Bool
	api := &testAPI{}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/config/folders":
			devs := []syncthing.FolderDevice{syncthing.NewFolderDevice("LOCAL-ID")}
			if !unshared.Load() {
				devs = append(devs, syncthing.NewFolderDevice("REMOTE"))
			}
			_ = json.NewEncoder(w).Encode([]syncthing.Folder{{ID: "folder", Paused: paused.Load(), Devices: devs}})
		case "/rest/db/completion":
			completions.Add(1)
			writeSessionJSON(w, `{"remoteState":"valid"}`)
		case "/rest/system/connections":
			if offline.Load() {
				writeSessionJSON(w, `{"connections":{}}`)
				return
			}
			api.ServeHTTP(w, r)
		default:
			api.ServeHTTP(w, r)
		}
	}), "inactive", "LOCAL-ID")
	check := func(step, want string, queries int32) {
		t.Helper()
		got := remoteStateOf(refreshAndLoad(t, s), "folder", "REMOTE")
		if got != want || completions.Load() != queries {
			t.Fatalf("%s: state=%s queries=%d, want %s and %d", step, got, completions.Load(), want, queries)
		}
	}
	completion := func(state string) {
		s.applyEvents([]syncthing.Event{{Type: "FolderCompletion",
			Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"` + state + `"}`)}})
	}
	check("first load", "valid", 1)
	check("later refresh", "valid", 1)
	completion("notSharing")
	check("event survives refresh", "notSharing", 1)
	offline.Store(true)
	check("offline device", "unknown", 1)
	offline.Store(false)
	check("reconnect waits for event", "unknown", 1)
	completion("valid")
	check("event after reconnect", "valid", 1)
	s.applyEvents([]syncthing.Event{{Type: "ConfigSaved"}})
	check("local config save does not requery", "valid", 1)
	unshared.Store(true)
	check("local unshare", "absent", 1)
	unshared.Store(false)
	check("local reshare asks again", "valid", 2)
	paused.Store(true)
	check("local pause", "unknown", 2)
	paused.Store(false)
	check("local resume asks again", "valid", 3)
	s.resetSharing()
	check("reset asks again", "valid", 4)
}

func TestSlowFolderDoesNotStarveQuietFolderOrBlockRefresh(t *testing.T) {
	release := make(chan struct{})
	var lookups atomic.Int32
	api := &testAPI{}
	peers := []string{"P1", "P2", "P3", "P4", "P5"}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/config/devices":
			devs := []syncthing.Device{{DeviceID: "LOCAL-ID"}}
			for _, p := range peers {
				devs = append(devs, syncthing.Device{DeviceID: p})
			}
			_ = json.NewEncoder(w).Encode(devs)
		case "/rest/system/connections":
			conns := map[string]syncthing.Connection{}
			for _, p := range peers {
				conns[p] = syncthing.Connection{Connected: true}
			}
			_ = json.NewEncoder(w).Encode(syncthing.Connections{Connections: conns})
		case "/rest/config/folders":
			bigDevs := []syncthing.FolderDevice{syncthing.NewFolderDevice("LOCAL-ID")}
			for _, p := range peers {
				bigDevs = append(bigDevs, syncthing.NewFolderDevice(p))
			}
			_ = json.NewEncoder(w).Encode([]syncthing.Folder{
				{ID: "a-big", Devices: bigDevs},
				{ID: "b-quiet", Devices: []syncthing.FolderDevice{syncthing.NewFolderDevice("LOCAL-ID"), syncthing.NewFolderDevice("P1")}},
			})
		case "/rest/db/status":
			files := 300
			if r.URL.Query().Get("folder") == "a-big" {
				files = 960000
			}
			writeSessionJSON(w, fmt.Sprintf(`{"state":"idle","globalFiles":%d}`, files))
		case "/rest/db/completion":
			lookups.Add(1)
			if r.URL.Query().Get("folder") == "a-big" {
				<-release
			}
			writeSessionJSON(w, `{"remoteState":"valid"}`)
		default:
			api.ServeHTTP(w, r)
		}
	}), "inactive", "LOCAL-ID")
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		s.LoadSharing(context.Background())
	}()
	waitForSharing(t, "quiet folder settled and workers busy", func() bool {
		return remoteStateOf(s.Current(), "b-quiet", "P1") == "valid" && lookups.Load() >= 5
	})
	published, err := s.Refresh(context.Background())
	if err != nil || remoteStateOf(published, "b-quiet", "P1") != "valid" {
		t.Fatalf("refresh during slow lookups failed or lost quiet state: %v", err)
	}
	close(release)
	<-done
	for _, p := range peers {
		if got := remoteStateOf(s.Current(), "a-big", p); got != "valid" {
			t.Errorf("a-big/%s = %s, want valid", p, got)
		}
	}
	if lookups.Load() != 6 {
		t.Fatalf("lookups = %d, want 6", lookups.Load())
	}
}

func TestStaleSharingAnswerIsDropped(t *testing.T) {
	t.Run("after FolderCompletion event", func(t *testing.T) {
		release := make(chan struct{})
		started := make(chan struct{}, 1)
		api := &testAPI{}
		s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path == "/rest/db/completion" {
				started <- struct{}{}
				<-release
				writeSessionJSON(w, `{"remoteState":"valid"}`)
				return
			}
			api.ServeHTTP(w, r)
		}), "inactive", "LOCAL-ID")
		if _, err := s.Refresh(context.Background()); err != nil {
			t.Fatal(err)
		}
		done := make(chan struct{})
		go func() { defer close(done); s.LoadSharing(context.Background()) }()
		<-started
		s.applyEvents([]syncthing.Event{{Type: "FolderCompletion",
			Data: []byte(`{"folder":"folder","device":"REMOTE","remoteState":"paused"}`)}})
		close(release)
		<-done
		if got := remoteStateOf(s.Current(), "folder", "REMOTE"); got != "paused" {
			t.Fatalf("state = %s, want paused", got)
		}
	})
	t.Run("after reset", func(t *testing.T) {
		first, second := make(chan struct{}), make(chan struct{})
		var calls atomic.Int32
		var mu sync.Mutex
		started := make(chan struct{}, 2)
		api := &testAPI{}
		s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path == "/rest/db/completion" {
				n := calls.Add(1)
				started <- struct{}{}
				if n == 1 {
					<-first
					writeSessionJSON(w, `{"remoteState":"valid"}`)
					return
				}
				<-second
				writeSessionJSON(w, `{"remoteState":"notSharing"}`)
				return
			}
			mu.Lock()
			defer mu.Unlock()
			api.ServeHTTP(w, r)
		}), "inactive", "LOCAL-ID")
		if _, err := s.Refresh(context.Background()); err != nil {
			t.Fatal(err)
		}
		done := make(chan struct{})
		go func() { defer close(done); s.LoadSharing(context.Background()) }()
		<-started
		s.resetSharing()
		if _, err := s.Refresh(context.Background()); err != nil {
			t.Fatal(err)
		}
		close(first)
		<-started
		if got := remoteStateOf(s.Current(), "folder", "REMOTE"); got != "unknown" {
			t.Fatalf("state before new answer = %s, want unknown", got)
		}
		close(second)
		<-done
		if got := remoteStateOf(s.Current(), "folder", "REMOTE"); got != "notSharing" {
			t.Fatalf("state = %s, want notSharing", got)
		}
	})
	t.Run("after peer disconnect", func(t *testing.T) {
		release := make(chan struct{})
		started := make(chan struct{}, 1)
		var offline atomic.Bool
		api := &testAPI{}
		s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			switch r.URL.Path {
			case "/rest/system/connections":
				if offline.Load() {
					writeSessionJSON(w, `{"connections":{}}`)
					return
				}
			case "/rest/db/completion":
				started <- struct{}{}
				<-release
				writeSessionJSON(w, `{"remoteState":"valid"}`)
				return
			}
			api.ServeHTTP(w, r)
		}), "inactive", "LOCAL-ID")
		if _, err := s.Refresh(context.Background()); err != nil {
			t.Fatal(err)
		}
		done := make(chan struct{})
		go func() { defer close(done); s.LoadSharing(context.Background()) }()
		<-started
		offline.Store(true)
		if _, err := s.Refresh(context.Background()); err != nil {
			t.Fatal(err)
		}
		close(release)
		<-done
		if got := remoteStateOf(s.Current(), "folder", "REMOTE"); got != "unknown" {
			t.Fatalf("offline peer state = %s, want unknown", got)
		}
	})
}

func TestSlowLookupDoesNotStallLaterPairAndCallerCtxIsIndependent(t *testing.T) {
	release := make(chan struct{})
	var releaseOnce sync.Once
	releaseAll := func() { releaseOnce.Do(func() { close(release) }) }
	t.Cleanup(releaseAll)

	var quietPaused atomic.Bool
	api := &testAPI{}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/events":
			select {
			case <-time.After(50 * time.Millisecond):
			case <-r.Context().Done():
			}
			writeSessionJSON(w, `[]`)
		case "/rest/config/folders":
			paused := "false"
			if quietPaused.Load() {
				paused = "true"
			}
			writeSessionJSON(w, `[{"id":"aaa-big","devices":[{"deviceID":"REMOTE"}]},`+
				`{"id":"zzz-quiet","paused":`+paused+`,"devices":[{"deviceID":"REMOTE"}]}]`)
		case "/rest/db/status":
			files := 3
			if r.URL.Query().Get("folder") == "aaa-big" {
				files = 1000000
			}
			writeSessionJSON(w, fmt.Sprintf(`{"state":"idle","globalFiles":%d}`, files))
		case "/rest/db/completion":
			if r.URL.Query().Get("folder") == "aaa-big" {
				select {
				case <-release:
				case <-r.Context().Done():
					return
				}
			}
			writeSessionJSON(w, `{"remoteState":"valid"}`)
		default:
			api.ServeHTTP(w, r)
		}
	}), "inactive", "LOCAL-ID")

	// A caller-scoped Refresh context ending early must not cancel background lookups.
	short, cancelShort := context.WithCancel(context.Background())
	if _, err := s.Refresh(short); err != nil {
		t.Fatal(err)
	}
	cancelShort()

	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	waitForSharing(t, "initial quiet folder", func() bool {
		return remoteStateOf(s.Current(), "zzz-quiet", "REMOTE") == "valid"
	})
	quietPaused.Store(true)
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	quietPaused.Store(false)
	if _, err := s.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	// aaa-big is still holding one worker; three idle workers must serve zzz-quiet at once.
	waitForSharing(t, "resumed quiet folder while big lookup is held", func() bool {
		return remoteStateOf(s.Current(), "zzz-quiet", "REMOTE") == "valid"
	})
}

func TestStreamPublishesSharingAnswers(t *testing.T) {
	api := &testAPI{}
	s := newTestSession(t, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/rest/events":
			if r.URL.Query().Get("timeout") != "0" {
				select {
				case <-time.After(50 * time.Millisecond):
				case <-r.Context().Done():
					return
				}
			}
			writeSessionJSON(w, `[]`)
		case "/rest/db/completion":
			writeSessionJSON(w, `{"remoteState":"valid"}`)
		default:
			api.ServeHTTP(w, r)
		}
	}), "inactive", "LOCAL-ID")
	if published, err := s.Refresh(context.Background()); err != nil ||
		remoteStateOf(published, "folder", "REMOTE") != "unknown" {
		t.Fatalf("refresh waited for sharing: %v", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	updates := s.Updates(ctx)
	defer cancelEventUpdates(t, cancel, updates)
	deadline := time.After(3 * time.Second)
	for {
		select {
		case update := <-updates:
			if remoteStateOf(update, "folder", "REMOTE") == "valid" {
				return
			}
		case <-deadline:
			t.Fatal("sharing answer was not published")
		}
	}
}
