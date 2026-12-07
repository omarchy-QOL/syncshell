package session

import (
	"context"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

const (
	eventPollSeconds        = 1
	deviceTelemetryInterval = 10 * time.Second
)

var eventTypes = []string{
	"ConfigSaved", "ClusterConfigReceived", "FolderCompletion",
	"DeviceConnected", "DeviceDisconnected", "DevicePaused",
	"DeviceResumed", "DownloadProgress",
	"FolderErrors", "FolderPaused", "FolderResumed",
	"FolderSummary", "ItemFinished", "ItemStarted", "LocalIndexUpdated",
	"PendingDevicesChanged", "PendingFoldersChanged", "DeviceDiscovered",
	"RemoteDownloadProgress", "StateChanged",
	"StartupComplete",
}

// Updates starts the one Event API cursor and returns complete changed state.
func (s *Session) Updates(ctx context.Context) <-chan PublishedSnapshot {
	updates := make(chan PublishedSnapshot, 1)
	started := false
	s.eventsOnce.Do(func() {
		started = true
		go s.eventLoop(ctx, updates)
		go s.sharingLoop(ctx, updates)
	})
	if !started {
		close(updates)
	}
	return updates
}

func (s *Session) eventLoop(ctx context.Context, updates chan PublishedSnapshot) {
	defer func() {
		s.emitMu.Lock()
		s.updatesClosed = true
		close(updates)
		s.emitMu.Unlock()
	}()
	cursor, retry := s.initializeEvents(ctx, updates)
	if retry < 0 {
		return
	}
	// Seed the cursor before hydration so startup changes are not skipped.
	if s.Current().Revision == 0 {
		published, _ := s.Refresh(ctx)
		emitLatest(updates, published)
	}
	// A successful event request does not prove snapshot hydration succeeded.
	if !s.Current().State.Connection.Online {
		retry = max(1, retry)
	}
	nextRefresh := time.Now().Add(s.RefreshInterval())
	nextLifecycle := time.Now().Add(s.ProbeInterval())
	nextTelemetry := time.Now().Add(deviceTelemetryInterval)
	nextActivity := time.Now().Add(activityCycle)
	gate := hydrationGate{interval: s.hydrationInterval}
	for {
		since, limit := cursor, 256
		if retry > 0 {
			since, limit = 0, 1
		}
		events, err := s.client.Events(ctx, since, limit, eventPollSeconds, eventTypes)
		if err != nil {
			if ctx.Err() != nil {
				return
			}
			emitLatest(updates, s.setFresh(false))
			delay := retryDelay(retry)
			now := time.Now()
			for _, deadline := range []time.Time{
				nextRefresh, nextLifecycle, nextTelemetry, nextActivity,
			} {
				if remaining := deadline.Sub(now); remaining < delay {
					delay = max(0, remaining)
				}
			}
			if !waitContext(ctx, delay) {
				return
			}
			retry++
			s.reconcileScheduled(ctx, updates, time.Now(), &gate,
				&nextRefresh, &nextLifecycle, &nextTelemetry, &nextActivity)
			continue
		}
		if retry > 0 { // preserve unread activity when the old sequence survives
			if len(events) == 0 || events[len(events)-1].ID < cursor {
				cursor = 0
			}
			s.resetSharing() // events may have been missed
			published, _ := s.Refresh(ctx)
			emitLatest(updates, published)
			nextRefresh = time.Now().Add(s.RefreshInterval())
			nextLifecycle = time.Now().Add(s.ProbeInterval())
			nextTelemetry = time.Now().Add(deviceTelemetryInterval)
			gate.done(time.Now())
			retry = 0
			continue
		}
		if len(events) > 0 {
			gap := eventDiscontinuity(cursor, events)
			cursor = events[len(events)-1].ID
			// Report files first: a refresh can take a second under load.
			if s.processActivityEvents(ctx, events, time.Now()) {
				emitLatest(updates, s.publishActivity(false, time.Now()))
			}
			effect := s.applyEvents(events)
			if gap {
				s.resetSharing()
			}
			if effect.changed {
				emitLatest(updates, s.Current())
			}
			if gap || effect.hydrate {
				gate.request()
			}
		}
		// The 1s event long-poll lets a trailing hydration run promptly.
		if finished := time.Unix(0, s.bgFinished.Load()); finished.After(gate.last) {
			gate.last = finished // the interval counts from the end of a refresh
		}
		if gate.due(time.Now()) {
			s.refreshInBackground(ctx, updates)
			nextRefresh = time.Now().Add(s.RefreshInterval())
			nextLifecycle = time.Now().Add(s.ProbeInterval())
			nextTelemetry = time.Now().Add(deviceTelemetryInterval)
			gate.done(time.Now())
		}
		s.reconcileScheduled(ctx, updates, time.Now(), &gate,
			&nextRefresh, &nextLifecycle, &nextTelemetry, &nextActivity)
	}
}

func (s *Session) reconcileScheduled(
	ctx context.Context,
	updates chan PublishedSnapshot,
	now time.Time,
	gate *hydrationGate,
	nextRefresh, nextLifecycle, nextTelemetry, nextActivity *time.Time,
) {
	select {
	case <-s.configChanged:
		*nextRefresh = now
		*nextLifecycle = now
		*nextTelemetry = now
	default:
	}
	if !now.Before(*nextActivity) {
		emitLatest(updates, s.publishActivity(true, now))
		*nextActivity = now.Add(activityCycle)
	}
	if !now.Before(*nextRefresh) {
		s.refreshInBackground(ctx, updates)
		gate.done(time.Now())
		*nextRefresh = now.Add(s.RefreshInterval())
		*nextLifecycle = now.Add(s.ProbeInterval())
		*nextTelemetry = now.Add(deviceTelemetryInterval)
	} else {
		if !now.Before(*nextTelemetry) {
			emitLatest(updates, s.refreshDeviceTelemetry(ctx))
			*nextTelemetry = now.Add(deviceTelemetryInterval)
		}
		if !now.Before(*nextLifecycle) {
			emitLatest(updates, s.refreshLifecycle(ctx))
			*nextLifecycle = now.Add(s.ProbeInterval())
		}
	}
}

func (s *Session) initializeEvents(
	ctx context.Context,
	updates chan PublishedSnapshot,
) (int64, int) {
	events, err := s.client.Events(ctx, 0, 1, 0, eventTypes)
	if err != nil {
		emitLatest(updates, s.setFresh(false))
		if ctx.Err() != nil {
			return 0, -1
		}
		return 0, 1
	}
	if len(events) == 0 {
		return 0, 0
	}
	return events[len(events)-1].ID, 0
}

func (s *Session) setFresh(fresh bool) PublishedSnapshot {
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	if s.current.Revision != 0 && s.current.State.Connection.Fresh != fresh {
		s.current.State.Connection.Fresh = fresh
		s.current.Revision++
	}
	return clonePublished(s.current)
}

func eventDiscontinuity(cursor int64, events []syncthing.Event) bool {
	expected := cursor + 1
	for index, event := range events {
		if (cursor != 0 || index > 0) && event.ID != expected {
			return true
		}
		expected = event.ID + 1
	}
	return false
}

func retryDelay(attempt int) time.Duration {
	if attempt > 5 {
		attempt = 5
	}
	base := 250 * time.Millisecond * time.Duration(1<<attempt)
	jitter := time.Duration((attempt*97+53)%101) * time.Millisecond
	return base + jitter
}

func waitContext(ctx context.Context, duration time.Duration) bool {
	timer := time.NewTimer(duration)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return false
	case <-timer.C:
		return true
	}
}

func emitLatest(updates chan PublishedSnapshot, published PublishedSnapshot) {
	if published.Revision == 0 {
		return
	}
	select {
	case updates <- published:
		return
	default:
	}
	// Two goroutines emit: never replace a newer snapshot with an older one.
	select {
	case waiting, open := <-updates:
		if open && waiting.Revision > published.Revision {
			published = waiting
		}
	default:
	}
	select {
	case updates <- published:
	default:
	}
}

// refreshInBackground keeps the event loop reading events while Syncthing is
// read. Requests made while one refresh runs collapse into one more.
func (s *Session) refreshInBackground(ctx context.Context, updates chan PublishedSnapshot) {
	s.bgMu.Lock()
	if s.bgRunning {
		s.bgAgain = true
		s.bgMu.Unlock()
		return
	}
	s.bgRunning = true
	s.bgMu.Unlock()
	go func() {
		for {
			published, _ := s.Refresh(ctx)
			s.emitMu.Lock()
			if !s.updatesClosed {
				emitLatest(updates, published)
			}
			s.emitMu.Unlock()
			s.bgFinished.Store(time.Now().UnixNano())
			s.bgMu.Lock()
			if !s.bgAgain || ctx.Err() != nil {
				s.bgRunning = false
				s.bgMu.Unlock()
				return
			}
			s.bgAgain = false
			s.bgMu.Unlock()
		}
	}()
}
