package session

import (
	"context"
	"sync"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

type sharingKey struct {
	folder, device string
}

func (s *Session) storeSharing(key sharingKey, state string) {
	if s.sharing == nil {
		s.sharing = make(map[sharingKey]string)
	}
	s.sharing[key] = state
}

// resetSharing makes the next hydration query remote sharing again, for changes
// whose FolderCompletion events may be missing.
func (s *Session) resetSharing() {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	s.sharingLoaded = false
}

func knownRemoteState(state string) bool {
	switch state {
	case "valid", "paused", "notSharing":
		return true
	}
	return false
}

type sharingPair struct {
	folderID string
	member   *FolderDevice
}

// loadRemoteSharing fills in remote states. /rest/db/completion costs seconds
// of CPU on large folders and Syncthing pushes the same data as
// FolderCompletion events, so it is queried only until sharing is loaded.
func (s *Session) loadRemoteSharing(ctx context.Context, folders []Folder,
	devices []syncthing.Device, connections syncthing.Connections, localID string,
) {
	connected := make(map[string]bool, len(devices))
	for _, device := range devices {
		connected[device.DeviceID] = !device.Paused && connections.Connections[device.DeviceID].Connected
	}
	var pairs []sharingPair
	for _, folder := range folders {
		if folder.Paused {
			continue
		}
		for i := range folder.Devices {
			member := &folder.Devices[i]
			if member.ID != localID && connected[member.ID] {
				pairs = append(pairs, sharingPair{folder.ID, member})
			}
		}
	}
	if s.sharingLoaded {
		for _, pair := range pairs {
			if state, exists := s.sharing[sharingKey{pair.folderID, pair.member.ID}]; exists {
				pair.member.RemoteState = state
			}
		}
	} else {
		s.querySharing(ctx, pairs)
		// Loaded even if the query ran out of its budget: asking again on
		// every hydration is the load this avoids. Events fill in the rest.
		s.sharingLoaded = ctx.Err() == nil
	}
	// Rebuilding drops removed pairs and devices that went offline.
	s.sharing = make(map[sharingKey]string, len(pairs))
	for _, pair := range pairs {
		if knownRemoteState(pair.member.RemoteState) {
			s.sharing[sharingKey{pair.folderID, pair.member.ID}] = pair.member.RemoteState
		}
	}
}

// Optional peer metadata must not hold up the local folder snapshot indefinitely.
func (s *Session) querySharing(ctx context.Context, pairs []sharingPair) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	jobs := make(chan sharingPair)
	var workers sync.WaitGroup
	for i := 0; i < 4; i++ {
		workers.Add(1)
		go func() {
			defer workers.Done()
			for job := range jobs {
				completion, err := s.client.FolderCompletion(ctx, job.folderID, job.member.ID)
				if err == nil && knownRemoteState(completion.RemoteState) {
					job.member.RemoteState = completion.RemoteState
				}
			}
		}()
	}
enqueue:
	for _, pair := range pairs {
		select {
		case jobs <- pair:
		case <-ctx.Done():
			break enqueue
		}
	}
	close(jobs)
	workers.Wait()
}
