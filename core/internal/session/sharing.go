package session

import (
	"context"
	"sort"
	"sync"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// Syncthing cannot cancel a completion query, so a lookup waits for its answer
// (bounded by the client's lookup timeout) rather than repeating the work.
const sharingWorkers = 4

type sharingKey struct {
	folder, device string
}

// sharingEntry records a pair's remote state (empty while pending or offline)
// and a monotonic sequence token that rejects answers overtaken by events,
// disconnects, pauses, or resets.
type sharingEntry struct {
	state string
	seq   uint64
}

type sharingJob struct {
	key   sharingKey
	files int
	seq   uint64
}

func (s *Session) recordSharingEvent(key sharingKey, state string) {
	if s.sharing == nil {
		s.sharing = make(map[sharingKey]sharingEntry)
	}
	s.sharingSeq++
	s.sharing[key] = sharingEntry{state: state, seq: s.sharingSeq}
}

// resetSharing forgets every remote state and asks again after missed events.
// In-flight lookups carry an older seq and are dropped when they return.
func (s *Session) resetSharing() {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	s.sharing = nil
	s.sharingQueue = nil
	s.sharingSeq++
}

func knownRemoteState(state string) bool {
	switch state {
	case "valid", "paused", "notSharing":
		return true
	}
	return false
}

// loadRemoteSharing applies known remote states without I/O and queues any
// unasked connected pairs for background lookup, small folders first.
func (s *Session) loadRemoteSharing(folders []Folder, devices []syncthing.Device,
	connections syncthing.Connections, localID string,
) {
	connected := make(map[string]bool, len(devices))
	for _, device := range devices {
		connected[device.DeviceID] = !device.Paused && connections.Connections[device.DeviceID].Connected
	}
	configured := make(map[sharingKey]bool)
	var unasked []sharingJob
	for _, folder := range folders {
		if folder.Paused {
			continue
		}
		for i := range folder.Devices {
			member := &folder.Devices[i]
			if member.ID == localID {
				continue
			}
			key := sharingKey{folder.ID, member.ID}
			configured[key] = true
			if !connected[member.ID] {
				// Offline peers lose cached state and rely on FolderCompletion
				// on reconnect; bumping seq drops any pre-disconnect lookup.
				if _, ok := s.sharing[key]; ok {
					s.sharingSeq++
					s.sharing[key] = sharingEntry{seq: s.sharingSeq}
				}
				continue
			}
			if entry, ok := s.sharing[key]; ok {
				if entry.state != "" {
					member.RemoteState = entry.state
				}
				continue
			}
			if s.sharing == nil {
				s.sharing = make(map[sharingKey]sharingEntry)
			}
			s.sharingSeq++
			s.sharing[key] = sharingEntry{seq: s.sharingSeq}
			unasked = append(unasked, sharingJob{key, folder.Status.GlobalFiles, s.sharingSeq})
		}
	}
	// Dropping paused or unshared pairs asks them again when they return.
	for key := range s.sharing {
		if !configured[key] {
			delete(s.sharing, key)
		}
	}
	if len(unasked) == 0 {
		return
	}
	s.sharingQueue = append(s.sharingQueue, unasked...)
	sort.SliceStable(s.sharingQueue, func(i, j int) bool {
		return s.sharingQueue[i].files < s.sharingQueue[j].files
	})
	s.wakeSharing()
}

// LoadSharing looks up every queued pair and returns once nothing is queued or
// under way, for one-shot commands. Streaming sessions keep the same workers
// waiting so a pair queued during a slow lookup is taken at once.
func (s *Session) LoadSharing(ctx context.Context) { s.runSharingWorkers(ctx, true) }

func (s *Session) runSharingWorkers(ctx context.Context, untilIdle bool) {
	var workers sync.WaitGroup
	for range sharingWorkers {
		workers.Go(func() {
			for ctx.Err() == nil {
				job, ok, idle := s.nextSharingJob()
				if !ok {
					if untilIdle && idle {
						s.wakeSharing() // let sibling workers exit too
						return
					}
					select {
					case <-ctx.Done():
						return
					case <-s.sharingWake:
					}
					continue
				}
				completion, err := s.client.FolderCompletion(ctx, job.key.folder, job.key.device)
				s.applySharingAnswer(job, completion.RemoteState, err)
				s.wakeSharing()
			}
		})
	}
	workers.Wait()
}

func (s *Session) wakeSharing() {
	select {
	case s.sharingWake <- struct{}{}:
	default:
	}
}

// nextSharingJob claims the next valid pair; idle reports that nothing is
// queued and no lookup is under way.
func (s *Session) nextSharingJob() (job sharingJob, ok, idle bool) {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	for len(s.sharingQueue) > 0 {
		job = s.sharingQueue[0]
		s.sharingQueue = s.sharingQueue[1:]
		if entry, exists := s.sharing[job.key]; exists && entry.seq == job.seq {
			s.sharingUnderWay++
			if len(s.sharingQueue) > 0 {
				s.wakeSharing()
			}
			return job, true, false
		}
	}
	return sharingJob{}, false, s.sharingUnderWay == 0
}

// applySharingAnswer patches one looked-up state unless overtaken by an event,
// disconnect, pause, or reset.
func (s *Session) applySharingAnswer(job sharingJob, state string, err error) {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	s.sharingUnderWay--
	entry, ok := s.sharing[job.key]
	if err != nil || !ok || entry.seq != job.seq || !knownRemoteState(state) {
		return
	}
	s.sharing[job.key] = sharingEntry{state: state, seq: job.seq}
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	if s.patchFolderRemoteState(job.key, state) {
		s.current.Revision++
		s.sharingChanged.Store(true) // eventLoop emits it
	}
}

// patchFolderRemoteState updates one member's remote state; stateMu must be held.
func (s *Session) patchFolderRemoteState(key sharingKey, state string) bool {
	folder := s.folderRef(key.folder)
	if folder == nil || folder.Paused {
		return false
	}
	changed := false
	for index := range folder.Devices {
		member := &folder.Devices[index]
		if member.ID == key.device && member.RemoteState != state {
			member.RemoteState = state
			changed = true
		}
	}
	return changed
}
