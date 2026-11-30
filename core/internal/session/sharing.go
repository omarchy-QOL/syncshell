package session

import (
	"context"
	"sync"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// /rest/db/completion walks the folder database for the requested device and
// costs seconds of CPU on folders with ~10^6 items. Remote sharing state only
// changes with cluster topology, so confirmed states are cached and refreshed
// by Syncthing's own FolderCompletion events, topology events, or a long TTL.
const (
	remoteSharingTTL        = 15 * time.Minute
	remoteSharingFailureTTL = 3 * time.Minute
)

type remoteSharingEntry struct {
	state string // empty after a failed or inconclusive lookup
	at    time.Time
}

func remoteSharingKey(folderID, deviceID string) string {
	return folderID + "\x00" + deviceID
}

func (s *Session) storeRemoteSharing(folderID, deviceID, state string, now time.Time) {
	s.remoteMu.Lock()
	defer s.remoteMu.Unlock()
	if s.remoteSharing == nil {
		s.remoteSharing = make(map[string]remoteSharingEntry)
	}
	s.remoteSharing[remoteSharingKey(folderID, deviceID)] = remoteSharingEntry{state: state, at: now}
}

func (s *Session) cachedRemoteSharing(folderID, deviceID string, now time.Time) (remoteSharingEntry, bool) {
	s.remoteMu.Lock()
	defer s.remoteMu.Unlock()
	entry, exists := s.remoteSharing[remoteSharingKey(folderID, deviceID)]
	if !exists {
		return entry, false
	}
	ttl := remoteSharingTTL
	if entry.state == "" {
		ttl = remoteSharingFailureTTL
	}
	return entry, now.Sub(entry.at) < ttl
}

// invalidateRemoteSharing forgets cached states after topology changes.
func (s *Session) invalidateRemoteSharing() {
	s.remoteMu.Lock()
	defer s.remoteMu.Unlock()
	s.remoteSharing = nil
}

// Optional peer metadata must not hold up the local folder snapshot indefinitely.
func (s *Session) loadRemoteSharing(ctx context.Context, folders []Folder,
	devices []syncthing.Device, connections syncthing.Connections, localID string,
) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	now := time.Now()
	connected := make(map[string]bool, len(devices))
	for _, device := range devices {
		connected[device.DeviceID] = !device.Paused && connections.Connections[device.DeviceID].Connected
	}
	type pair struct {
		folderID string
		member   *FolderDevice
	}
	jobs := make(chan pair)
	var workers sync.WaitGroup
	for i := 0; i < 4; i++ {
		workers.Add(1)
		go func() {
			defer workers.Done()
			for job := range jobs {
				completion, err := s.client.FolderCompletion(ctx, job.folderID, job.member.ID)
				if err != nil {
					if ctx.Err() == nil {
						s.storeRemoteSharing(job.folderID, job.member.ID, "", time.Now())
					}
					continue
				}
				state := ""
				if knownRemoteState(completion.RemoteState) {
					state = completion.RemoteState
					job.member.RemoteState = state
				}
				s.storeRemoteSharing(job.folderID, job.member.ID, state, time.Now())
			}
		}()
	}
enqueue:
	for _, folder := range folders {
		if folder.Paused {
			continue
		}
		for i := range folder.Devices {
			member := &folder.Devices[i]
			if member.ID == localID || !connected[member.ID] {
				continue
			}
			if entry, fresh := s.cachedRemoteSharing(folder.ID, member.ID, now); fresh {
				if entry.state != "" {
					member.RemoteState = entry.state
				}
				continue
			}
			select {
			case jobs <- pair{folder.ID, member}:
			case <-ctx.Done():
				break enqueue
			}
		}
	}
	close(jobs)
	workers.Wait()
}
