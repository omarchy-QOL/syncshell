package session

import (
	"context"
	"sort"
	"sync"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// Syncthing cannot cancel a completion query, so a lookup is waited for
// rather than dropped: the work is done either way.
const (
	defaultSharingLookupTimeout = 2 * time.Minute
	sharingWorkers              = 4
)

type sharingKey struct {
	folder, device string
}

// sharingJob is one pair to look up outside the refresh.
type sharingJob struct {
	key   sharingKey
	files int
	gen   uint64 // reset generation the job belongs to
	seen  uint64 // FolderCompletion events seen for the pair when it was queued
}

func (s *Session) storeSharing(key sharingKey, state string) {
	if s.sharing == nil {
		s.sharing = make(map[sharingKey]string)
	}
	s.sharing[key] = state
}

// resetSharing forgets every remote state and asks again, after events may
// have been missed. Answers still under way belong to the old generation and
// are dropped.
func (s *Session) resetSharing() {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	s.sharingGen++
	s.sharing = nil
	s.sharingAsked = nil
	s.sharingQueue = nil
}

func knownRemoteState(state string) bool {
	switch state {
	case "valid", "paused", "notSharing":
		return true
	}
	return false
}

// loadRemoteSharing fills in the remote states already known and queues the
// pairs never asked. It does no I/O: /rest/db/completion costs seconds on a
// large folder, and a refresh holds refreshMu.
func (s *Session) loadRemoteSharing(folders []Folder, devices []syncthing.Device,
	connections syncthing.Connections, localID string,
) {
	connected := make(map[string]bool, len(devices))
	for _, device := range devices {
		connected[device.DeviceID] = !device.Paused && connections.Connections[device.DeviceID].Connected
	}
	known := make(map[sharingKey]string)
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
				continue
			}
			if state, exists := s.sharing[key]; exists {
				member.RemoteState = state
				known[key] = state
			}
			if !s.sharingAsked[key] {
				unasked = append(unasked, sharingJob{key: key, files: folder.Status.GlobalFiles,
					gen: s.sharingGen, seen: s.sharingSeen[key]})
			}
		}
	}
	// A device that went offline loses its state and gets it back from the
	// FolderCompletion event Syncthing pushes when it reconnects. A pair that
	// was unshared or whose folder was paused is asked again when it returns:
	// Syncthing announces neither.
	s.sharing = known
	for key := range s.sharingAsked {
		if !configured[key] {
			delete(s.sharingAsked, key)
		}
	}
	if len(unasked) == 0 {
		return
	}
	if s.sharingAsked == nil {
		s.sharingAsked = make(map[sharingKey]bool)
	}
	for _, job := range unasked {
		s.sharingAsked[job.key] = true
	}
	// Small folders answer at once, so they go first.
	s.sharingQueue = append(s.sharingQueue, unasked...)
	sort.SliceStable(s.sharingQueue, func(i, j int) bool {
		return s.sharingQueue[i].files < s.sharingQueue[j].files
	})
	select {
	case s.sharingWake <- struct{}{}:
	default:
	}
}

// sharingLoop looks up queued pairs while the session streams updates.
func (s *Session) sharingLoop(ctx context.Context, updates chan PublishedSnapshot) {
	for {
		s.LoadSharing(ctx, func() {
			s.emitMu.Lock()
			if !s.updatesClosed {
				emitLatest(updates, s.Current())
			}
			s.emitMu.Unlock()
		})
		select {
		case <-ctx.Done():
			return
		case <-s.sharingWake:
		}
	}
}

// LoadSharing looks up every queued pair and returns when the queue is empty.
// One-shot commands call it after Refresh; a streaming session runs it in the
// background. changed is called after each answer that changed public state.
func (s *Session) LoadSharing(ctx context.Context, changed func()) {
	budget := s.sharingLookupTimeout
	if budget <= 0 {
		budget = defaultSharingLookupTimeout
	}
	var workers sync.WaitGroup
	for i := 0; i < sharingWorkers; i++ {
		workers.Add(1)
		go func() {
			defer workers.Done()
			for ctx.Err() == nil {
				job, ok := s.nextSharingJob()
				if !ok {
					return
				}
				lookup, cancel := context.WithTimeout(ctx, budget)
				completion, err := s.client.FolderCompletion(lookup, job.key.folder, job.key.device)
				gaveUp := lookup.Err() != nil && ctx.Err() == nil
				cancel()
				if err != nil {
					// A pair that did not answer in minutes is left to
					// Syncthing's events: asking again on every refresh is the
					// load this avoids. Any other failure is asked again.
					if !gaveUp {
						s.retrySharingLater(job)
					}
					continue
				}
				if s.applySharingAnswer(job, completion.RemoteState) && changed != nil {
					changed()
				}
			}
		}()
	}
	workers.Wait()
}

func (s *Session) nextSharingJob() (sharingJob, bool) {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	for len(s.sharingQueue) > 0 {
		job := s.sharingQueue[0]
		s.sharingQueue = s.sharingQueue[1:]
		if job.gen == s.sharingGen && s.sharingAsked[job.key] {
			return job, true
		}
	}
	return sharingJob{}, false
}

// applySharingAnswer patches one looked-up state like a FolderCompletion
// event. An answer is dropped when a reset or a newer event overtook it.
func (s *Session) applySharingAnswer(job sharingJob, state string) bool {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	if job.gen != s.sharingGen || s.sharingSeen[job.key] != job.seen ||
		!s.sharingAsked[job.key] || !knownRemoteState(state) {
		return false
	}
	s.storeSharing(job.key, state)
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	folder := s.folderRef(job.key.folder)
	if folder == nil || folder.Paused {
		return false
	}
	changed := false
	for index := range folder.Devices {
		member := &folder.Devices[index]
		if member.ID == job.key.device && member.RemoteState != state {
			member.RemoteState = state
			changed = true
		}
	}
	if changed {
		s.current.Revision++
	}
	return changed
}

// retrySharingLater lets a later hydration queue a pair whose lookup failed.
func (s *Session) retrySharingLater(job sharingJob) {
	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	if job.gen == s.sharingGen {
		delete(s.sharingAsked, job.key)
	}
}
