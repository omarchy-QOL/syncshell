package session

import (
	"context"
	"reflect"
	"sort"
	"sync"
	"sync/atomic"
	"time"

	"github.com/omarchy-QOL/syncshell/core/internal/desktop"
	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
	"github.com/omarchy-QOL/syncshell/core/internal/systemduser"
	"github.com/omarchy-QOL/syncshell/core/internal/webprofile"
)

// Config constructs one authoritative session.
type Config struct {
	ReadOnly            bool
	Discovery           syncthing.DiscoveryOptions
	Lifecycle           systemduser.Binding
	SystemdCommand      string
	ProbeInterval       time.Duration
	DesiredServiceState string
	WebProfile          webprofile.Policy
}

type deviceTransferSample struct {
	at       time.Time
	download int64
	upload   int64
}

type hydratedState struct {
	identity       Identity
	devices        []Device
	folders        []Folder
	pendingFolders map[string]PendingFolder
	pendingDevices []PendingDevice
	nearbyDevices  []NearbyDevice
	webUI          WebUI
	truncation     Truncation
	sharing        *sharingInput
}

// sharingInput is what the merge needs from the reads: the inputs of remote
// sharing, and the telemetry count from when the connections were read.
type sharingInput struct {
	devices     []syncthing.Device
	connections syncthing.Connections
	localID     string
	devicesSeen uint64
}

// Session owns refresh, public state, lifecycle classification, and mutation
// serialization for one selected instance.
type Session struct {
	readOnly       bool
	desktopEnabled bool
	desktop        *desktop.Bridge
	// Resolved on every hydrate, so an install after startup is found on refresh.
	syncthingBinary string
	client          *syncthing.Client
	target          syncthing.Target
	binding         systemduser.Binding
	lifecycle       systemduser.Controller
	webProfile      webprofile.Policy

	// refreshMu is the writer lock for everything a refresh loads. It is never
	// held while Syncthing or systemd is read: a refresh reads first and then
	// merges, so events, telemetry and sharing answers are applied meanwhile.
	// The merge keeps what they changed during the reads (folderSeq,
	// devicesSeq). Refreshes may overlap, so an action does not wait for the
	// background one; the one that started later wins. stateMu only guards
	// access to current.
	refreshMu     sync.Mutex
	flightStarted uint64 // guarded by refreshMu, like the next three
	flightMerged  uint64
	folderSeq     map[string]folderPatches
	devicesSeq    uint64 // bumped by device telemetry
	// flightMu is held for reading by a refresh and by a lifecycle probe, and
	// for writing to keep both out of a unit transition.
	flightMu   sync.RWMutex
	auxMu      sync.Mutex // externalLatched, deviceSamples, deviceConfigAddress
	bgMu       sync.Mutex
	bgRunning  bool
	bgAgain    bool
	bgFinished atomic.Int64 // when the last background refresh ended
	actionMu   sync.Mutex
	stateMu    sync.RWMutex
	current    PublishedSnapshot

	configMu            sync.RWMutex
	probeInterval       time.Duration
	refreshInterval     time.Duration
	desiredServiceState string
	configChanged       chan struct{}

	eventsOnce          sync.Once
	activityMu          sync.Mutex
	activityRecords     map[string]activityRecord
	finishedItems       map[string]time.Time
	rescansMu           sync.Mutex
	rescansInFlight     map[string]bool
	lastFile            *Activity
	lastFileUntil       time.Time
	activityIndex       int
	externalLatched     bool
	deviceSamples       map[string]deviceTransferSample
	deviceConfigAddress map[string]string

	hydrationInterval time.Duration
	// Remote sharing from FolderCompletion, guarded by refreshMu.
	sharing      map[sharingKey]string
	sharingAsked map[sharingKey]bool   // asked since the last reset
	sharingSeen  map[sharingKey]uint64 // FolderCompletion events per pair
	sharingGen   uint64
	sharingQueue []sharingJob
	sharingWake  chan struct{}
	// How long one lookup may take; a test shortens it.
	sharingLookupTimeout time.Duration

	emitMu        sync.Mutex // the sharing loader must not send on a closed channel
	updatesClosed bool
}

// New discovers exactly one target and constructs its sole session.
func New(ctx context.Context, config Config) (*Session, error) {
	target, err := syncthing.Discover(ctx, config.Discovery)
	if err != nil {
		return nil, err
	}
	client, err := syncthing.NewClient(target)
	if err != nil {
		return nil, err
	}
	interval := config.ProbeInterval
	if interval <= 0 {
		interval = 15 * time.Second
	}
	desired := config.DesiredServiceState
	if desired == "" {
		desired = "enabled"
	}
	return &Session{
		readOnly:             config.ReadOnly,
		syncthingBinary:      config.Discovery.SyncthingBinary,
		client:               client,
		target:               target,
		binding:              config.Lifecycle,
		lifecycle:            systemduser.Controller{Command: config.SystemdCommand},
		webProfile:           config.WebProfile,
		probeInterval:        interval,
		refreshInterval:      60 * time.Second,
		hydrationInterval:    5 * time.Second,
		desiredServiceState:  desired,
		configChanged:        make(chan struct{}, 1),
		sharingWake:          make(chan struct{}, 1),
		sharingLookupTimeout: defaultSharingLookupTimeout,
		activityRecords:      make(map[string]activityRecord),
		deviceSamples:        make(map[string]deviceTransferSample),
		deviceConfigAddress:  make(map[string]string),
	}, nil
}

// Current returns a copy of the latest immutable public state.
func (s *Session) Current() PublishedSnapshot {
	s.stateMu.RLock()
	defer s.stateMu.RUnlock()
	return clonePublished(s.current)
}

// ProbeInterval returns the current validated lifecycle probe interval.
func (s *Session) ProbeInterval() time.Duration {
	s.configMu.RLock()
	defer s.configMu.RUnlock()
	return s.probeInterval
}

// RefreshInterval returns the current authoritative reconciliation interval.
func (s *Session) RefreshInterval() time.Duration {
	s.configMu.RLock()
	defer s.configMu.RUnlock()
	return s.refreshInterval
}

// Refresh rebuilds authoritative state through the one selected client.
func (s *Session) Refresh(ctx context.Context) (PublishedSnapshot, error) {
	s.flightMu.RLock()
	defer s.flightMu.RUnlock()
	s.refreshMu.Lock()
	s.flightStarted++
	flight := s.flightStarted
	seen := s.patchesSeen()
	s.refreshMu.Unlock()

	snapshot, sharing, refreshErr := s.hydrate(ctx) // reads Syncthing, holds no writer lock

	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	if flight < s.flightMerged { // a refresh that started later already published
		return s.Current(), refreshErr
	}
	s.flightMerged = flight
	if sharing != nil {
		seen.devices = sharing.devicesSeen
	}
	s.mergeNewerState(&snapshot, seen, refreshErr != nil)
	if sharing != nil {
		s.loadRemoteSharing(snapshot.Folders, sharing.devices, sharing.connections, sharing.localID)
	}
	published := s.publish(snapshot)
	return published, refreshErr
}

// folderPatches counts the events that patched a folder, by the fields
// each kind of event carries.
type folderPatches struct {
	state   uint64 // StateChanged
	summary uint64 // FolderSummary
	errors  uint64 // FolderErrors
}

// mergeNewerState keeps what events patched while the refresh was reading.
// The refresh read each folder at some unknown earlier moment, so an event
// wins, but only for the fields it carries: no second refresh is needed.
func (s *Session) mergeNewerState(snapshot *Snapshot, seen patchesSeen, failed bool) {
	current := s.Current().State
	if failed { // the snapshot carries the state from before the reads
		snapshot.Identity, snapshot.Devices, snapshot.Folders = current.Identity, current.Devices, current.Folders
		snapshot.PendingFolders, snapshot.PendingDevices = current.PendingFolders, current.PendingDevices
		snapshot.NearbyDevices, snapshot.WebUI, snapshot.Truncation = current.NearbyDevices, current.WebUI, current.Truncation
		return
	}
	for index := range snapshot.Folders {
		status := &snapshot.Folders[index].Status
		now, before := s.folderSeq[snapshot.Folders[index].ID], seen.folders[snapshot.Folders[index].ID]
		patched := findFolder(current.Folders, snapshot.Folders[index].ID)
		if patched == nil || now == before {
			continue
		}
		if now.state != before.state {
			status.State = patched.Status.State
		}
		if now.summary != before.summary {
			status.Error, status.PullErrors = patched.Status.Error, patched.Status.PullErrors
			status.NeedTotalItems, status.NeedBytes = patched.Status.NeedTotalItems, patched.Status.NeedBytes
			status.GlobalFiles, status.GlobalBytes = patched.Status.GlobalFiles, patched.Status.GlobalBytes
		}
		if now.errors != before.errors {
			status.Errors = patched.Status.Errors
		}
	}
	if s.devicesSeq != seen.devices { // telemetry read the connections later
		for index := range snapshot.Devices {
			device := &snapshot.Devices[index]
			for _, newer := range current.Devices {
				if newer.ID == device.ID {
					device.Connected, device.Address = newer.Connected, newer.Address
					device.DownloadBps, device.UploadBps = newer.DownloadBps, newer.UploadBps
				}
			}
		}
	}
	snapshot.Counts = normalizedCounts(snapshot.Devices, snapshot.Folders, snapshot.Identity.DeviceID)
	s.configMu.RLock()
	snapshot.Lifecycle.DesiredState = s.desiredServiceState
	s.configMu.RUnlock()
}

// patchesSeen is what other writers had changed when a read of Syncthing
// began. refreshMu must be held to take it.
type patchesSeen struct {
	folders map[string]folderPatches
	devices uint64
	merged  uint64 // the last refresh that had published
}

func (s *Session) patchesSeen() patchesSeen {
	folders := make(map[string]folderPatches, len(s.folderSeq))
	for id, patches := range s.folderSeq {
		folders[id] = patches
	}
	return patchesSeen{folders, s.devicesSeq, s.flightMerged}
}

func (s *Session) setExternalLatched(latched bool) {
	s.auxMu.Lock()
	s.externalLatched = latched
	s.auxMu.Unlock()
}

func (s *Session) isExternalLatched() bool {
	s.auxMu.Lock()
	defer s.auxMu.Unlock()
	return s.externalLatched
}

// patchedFolder returns the folder's event counters to bump; refreshMu must
// be held.
func (s *Session) patchedFolder(id string, bump func(*folderPatches)) {
	if s.folderSeq == nil {
		s.folderSeq = make(map[string]folderPatches)
	}
	patches := s.folderSeq[id]
	bump(&patches)
	s.folderSeq[id] = patches
}

func installation(executable string) Installation {
	return Installation{ExecutablePath: boundedPath(executable), Available: executable != ""}
}

func (s *Session) hydrate(ctx context.Context) (Snapshot, *sharingInput, error) {
	previous := s.Current().State
	snapshot := Snapshot{
		Connection:     Connection{Phase: "loading", Endpoint: s.client.Endpoint()},
		Identity:       previous.Identity,
		Devices:        previous.Devices,
		Folders:        previous.Folders,
		PendingFolders: previous.PendingFolders,
		PendingDevices: previous.PendingDevices,
		NearbyDevices:  previous.NearbyDevices,
		Activity:       previous.Activity,
		WebUI:          previous.WebUI,
		Installation:   installation(syncthing.FindExecutable(s.syncthingBinary)),
		Truncation:     previous.Truncation,
	}
	if err := s.client.Health(ctx); err != nil {
		snapshot.Connection.Phase = "error"
		snapshot.Connection.Error = publicError(err)
		snapshot.Lifecycle = s.failureLifecycle(ctx)
		return snapshot, nil, err
	}
	snapshot.Connection.Healthy = true

	status, err := s.client.Status(ctx)
	if err != nil {
		snapshot.Connection.Phase = "error"
		snapshot.Connection.Error = publicError(err)
		snapshot.Lifecycle = s.failureLifecycle(ctx)
		snapshot.Lifecycle.Classification = "external"
		snapshot.Lifecycle.TargetMatch = false
		snapshot.Lifecycle.CanControl = false
		snapshot.Lifecycle.CanStart = false
		s.setExternalLatched(true)
		return snapshot, nil, err
	}
	snapshot.Connection.Authorized = true
	if expected := s.target.ExpectedDeviceID; expected != "" && expected != status.MyID {
		err = &syncthing.Error{Code: syncthing.ErrorIdentity, Op: "identity",
			Message: "Syncthing device identity does not match the selected target"}
		snapshot.Connection.Phase = "error"
		snapshot.Connection.Error = publicError(err)
		snapshot.Lifecycle = s.probeLifecycle(ctx, false)
		snapshot.Lifecycle.Classification = "external"
		snapshot.Lifecycle.TargetMatch = false
		snapshot.Lifecycle.CanControl = false
		snapshot.Lifecycle.CanStart = false
		s.setExternalLatched(true)
		return snapshot, nil, err
	}

	hydrated, err := s.loadAuthenticated(ctx, status)
	if err != nil {
		failed, failedErr := s.failedHydration(ctx, snapshot, err)
		return failed, nil, failedErr
	}
	snapshot.Identity = hydrated.identity
	snapshot.Devices = hydrated.devices
	snapshot.Folders = hydrated.folders
	snapshot.PendingFolders = hydrated.pendingFolders
	snapshot.PendingDevices = hydrated.pendingDevices
	snapshot.NearbyDevices = hydrated.nearbyDevices
	snapshot.WebUI = hydrated.webUI
	snapshot.Counts = normalizedCounts(hydrated.devices, hydrated.folders, snapshot.Identity.DeviceID)
	snapshot.Truncation = hydrated.truncation
	snapshot.Connection.Phase = "ready"
	snapshot.Connection.Online = true
	snapshot.Connection.Fresh = true
	snapshot.Connection.Error = nil
	snapshot.Lifecycle = s.probeLifecycle(ctx, true)
	s.setExternalLatched(snapshot.Lifecycle.Classification == "external")
	return snapshot, hydrated.sharing, nil
}

func (s *Session) loadAuthenticated(
	ctx context.Context,
	status syncthing.SystemStatus,
) (hydratedState, error) {
	version, err := s.client.Version(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	devices, err := s.client.Devices(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	folders, err := s.client.Folders(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	s.refreshMu.Lock()
	devicesSeen := s.devicesSeq
	s.refreshMu.Unlock()
	connections, err := s.client.Connections(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	normalizedFolders, omittedFolderErrors, err := s.loadFolders(ctx, folders)
	if err != nil {
		return hydratedState{}, err
	}
	pending, err := s.client.PendingFolders(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	pendingDevices, err := s.client.PendingDevices(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	discovery, err := s.client.DiscoveryCache(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	gui, err := s.client.GUIConfig(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	paths, err := s.client.SystemPaths(ctx)
	if err != nil {
		return hydratedState{}, err
	}
	truncation := collectionTruncation(devices, folders, pending)
	truncation.PendingDevices = max(0, len(pendingDevices)-maxPendingDevices)
	truncation.NearbyDevices = max(0,
		len(nearbyDeviceIDs(discovery, devices, status.MyID))-maxNearbyDevices)
	truncation.FolderErrors = omittedFolderErrors
	return hydratedState{
		sharing: &sharingInput{devices, connections, status.MyID, devicesSeen},
		identity: Identity{DeviceID: boundedIdentifier(status.MyID),
			Version: boundedLabel(version.Version)},
		devices:        s.normalizeDevices(devices, connections, time.Now()),
		folders:        normalizedFolders,
		pendingFolders: normalizePendingFolders(pending),
		pendingDevices: normalizePendingDevices(pendingDevices),
		nearbyDevices:  normalizeNearbyDevices(discovery, devices, status.MyID),
		webUI: WebUI{URL: webURL(s.client.Endpoint()), Theme: boundedIdentifier(gui.Theme),
			GUIAssets: boundedPath(paths.GUIAssets)},
		truncation: truncation,
	}, nil
}

func (s *Session) normalizeDevices(
	configured []syncthing.Device,
	connections syncthing.Connections,
	now time.Time,
) []Device {
	devices := normalizeDevices(configured, connections)
	addresses := make(map[string]string, len(devices))
	for _, device := range configured[:min(len(configured), maxDevices)] {
		addresses[boundedIdentifier(device.DeviceID)] =
			boundedLabel(preferredDeviceAddress(device.Addresses))
	}
	s.auxMu.Lock()
	s.deviceConfigAddress = addresses
	s.auxMu.Unlock()
	s.applyDeviceConnections(devices, connections, now)
	return devices
}

func (s *Session) applyDeviceConnections(
	devices []Device,
	connections syncthing.Connections,
	now time.Time,
) {
	s.auxMu.Lock()
	defer s.auxMu.Unlock()
	if s.deviceSamples == nil {
		s.deviceSamples = make(map[string]deviceTransferSample)
	}
	next := make(map[string]deviceTransferSample, len(devices))
	for index := range devices {
		device := &devices[index]
		connection := connections.Connections[device.ID]
		device.Connected = connection.Connected
		device.Address = boundedLabel(connection.Address)
		if device.Address == "" {
			device.Address = s.deviceConfigAddress[device.ID]
		}
		device.DownloadBps = 0
		device.UploadBps = 0
		if !connection.Connected {
			continue
		}
		current := deviceTransferSample{at: now, download: connection.InBytesTotal,
			upload: connection.OutBytesTotal}
		if previous, exists := s.deviceSamples[device.ID]; exists {
			seconds := now.Sub(previous.at).Seconds()
			if seconds > 0 && current.download >= previous.download &&
				current.upload >= previous.upload {
				device.DownloadBps = int64(float64(current.download-previous.download) / seconds)
				device.UploadBps = int64(float64(current.upload-previous.upload) / seconds)
			}
		}
		next[device.ID] = current
	}
	s.deviceSamples = next
}

func (s *Session) refreshDeviceTelemetry(ctx context.Context) PublishedSnapshot {
	s.refreshMu.Lock()
	seen := s.patchesSeen()
	s.refreshMu.Unlock()
	current := s.Current()
	if current.Revision == 0 || !current.State.Connection.Online {
		return current
	}
	connections, err := s.client.Connections(ctx) // no writer lock while reading
	if err != nil {
		return current
	}

	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	current = s.Current()
	if s.flightMerged != seen.merged { // a refresh read the connections later
		return current
	}
	devices := append([]Device(nil), current.State.Devices...)
	s.applyDeviceConnections(devices, connections, time.Now())
	counts := normalizedCounts(devices, current.State.Folders,
		current.State.Identity.DeviceID)
	if reflect.DeepEqual(devices, current.State.Devices) &&
		reflect.DeepEqual(counts, current.State.Counts) {
		return current
	}
	s.devicesSeq++
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	s.current.State.Devices = devices
	s.current.State.Counts = counts
	s.current.Revision++
	return clonePublished(s.current)
}

func (s *Session) loadFolders(
	ctx context.Context,
	folders []syncthing.Folder,
) ([]Folder, int, error) {
	result := make([]Folder, 0, min(len(folders), maxFolders))
	omittedErrors := 0
	for _, folder := range folders[:min(len(folders), maxFolders)] {
		status, err := s.client.FolderStatus(ctx, folder.ID)
		if err != nil {
			return nil, 0, err
		}
		errorsResponse, err := s.client.FolderErrors(ctx, folder.ID)
		if err != nil {
			return nil, 0, err
		}
		normalized, omitted := normalizeFolder(folder, status, errorsResponse)
		result = append(result, normalized)
		omittedErrors += omitted
	}
	sort.Slice(result, func(i, j int) bool { return result[i].ID < result[j].ID })
	return result, omittedErrors, nil
}

func (s *Session) failedHydration(ctx context.Context, snapshot Snapshot, err error) (Snapshot, error) {
	snapshot.Connection.Phase = "error"
	snapshot.Connection.Error = publicError(err)
	snapshot.Lifecycle = s.failureLifecycle(ctx)
	return snapshot, err
}

func (s *Session) failureLifecycle(ctx context.Context) systemduser.State {
	state := s.probeLifecycle(ctx, false)
	if s.isExternalLatched() {
		state.Classification = "external"
		state.CanControl = false
		state.CanStart = false
	}
	return state
}

func (s *Session) probeLifecycle(ctx context.Context, apiOnline bool) systemduser.State {
	state := s.lifecycle.Probe(ctx, s.binding, systemduser.Target{
		ConfigPath: s.target.ConfigPath,
		Local:      s.target.Local,
		Automatic:  s.target.Automatic,
	}, apiOnline)
	s.configMu.RLock()
	state.DesiredState = s.desiredServiceState
	s.configMu.RUnlock()
	return state
}

func (s *Session) refreshLifecycle(ctx context.Context) PublishedSnapshot {
	s.refreshMu.Lock()
	seen := s.patchesSeen()
	s.refreshMu.Unlock()
	current := s.Current()
	if current.Revision == 0 {
		return current
	}
	// The probe starts a process: no writer lock while it runs. flightMu keeps
	// it out of a unit transition, like a refresh.
	s.flightMu.RLock()
	state := s.probeLifecycle(ctx, true)
	if !current.State.Connection.Online {
		state = s.failureLifecycle(ctx)
	}
	s.flightMu.RUnlock()

	s.refreshMu.Lock()
	defer s.refreshMu.Unlock()
	// A refresh probes as its last read, so one that published meanwhile
	// probed later than this.
	if s.flightMerged != seen.merged {
		return s.Current()
	}
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	if desired := s.current.State.Lifecycle.DesiredState; desired != "" {
		state.DesiredState = desired
	}
	if !reflect.DeepEqual(s.current.State.Lifecycle, state) {
		s.current.State.Lifecycle = state
		s.current.Revision++
	}
	return clonePublished(s.current)
}

func (s *Session) publish(snapshot Snapshot) PublishedSnapshot {
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	// Activity is not hydrated: keep what the event loop published meanwhile.
	snapshot.Activity = s.current.State.Activity
	if s.current.Revision == 0 || !reflect.DeepEqual(s.current.State, snapshot) {
		s.current.Revision++
		s.current.State = snapshot
	}
	return clonePublished(s.current)
}

// Configure applies validated operational intent in memory only.
func (s *Session) Configure(config OperationalConfig) ActionResult {
	if result := validateOperationalConfig(config); result != nil {
		return *result
	}
	s.configMu.Lock()
	if config.ProbeIntervalSeconds != nil {
		s.probeInterval = time.Duration(*config.ProbeIntervalSeconds) * time.Second
	}
	if config.RefreshIntervalSeconds != nil {
		s.refreshInterval = time.Duration(*config.RefreshIntervalSeconds) * time.Second
	}
	if config.DesiredServiceState != nil {
		s.desiredServiceState = *config.DesiredServiceState
	}
	desired := s.desiredServiceState
	s.configMu.Unlock()
	select {
	case s.configChanged <- struct{}{}:
	default:
	}
	s.publishDesiredState(desired)
	return ActionResult{OK: true}
}

func validateOperationalConfig(config OperationalConfig) *ActionResult {
	if config.ProbeIntervalSeconds != nil {
		seconds := *config.ProbeIntervalSeconds
		if seconds < 1 || seconds > 3600 {
			result := rejected("invalid_config", "probe interval must be between 1 and 3600 seconds")
			return &result
		}
	}
	if config.RefreshIntervalSeconds != nil {
		seconds := *config.RefreshIntervalSeconds
		if seconds < 60 || seconds > 3600 {
			result := rejected("invalid_config",
				"refresh interval must be between 60 and 3600 seconds")
			return &result
		}
	}
	if config.DesiredServiceState != nil {
		state := *config.DesiredServiceState
		if state != "enabled" && state != "disabled" {
			result := rejected("invalid_config", "desired service state must be enabled or disabled")
			return &result
		}
	}
	return nil
}

func (s *Session) publishDesiredState(desired string) {
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	if s.current.Revision == 0 || s.current.State.Lifecycle.DesiredState == desired {
		return
	}
	s.current.State.Lifecycle.DesiredState = desired
	s.current.Revision++
}
