// Package iimanage installs, updates, removes, and recovers Syncshell hooks
// and payloads inside an Illogical Impulse Quickshell tree.
package iimanage

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"runtime"
	"sort"
	"strings"
	"time"
)

const (
	// ReceiptFile records installed hooks and verified checksums inside <root>/syncshell.
	ReceiptFile = ".syncshell-install.json"
	// TransactionDir holds recovery state during an in-flight install/update/remove.
	TransactionDir = ".syncshell-transaction"
)

var allowedHookPaths = map[string]bool{
	"shell.qml":                     true,
	"modules/ii/bar/BarContent.qml": true,
	"modules/ii/verticalBar/VerticalBarContent.qml": true,
	"modules/waffle/bar/WaffleBarContent.qml":       true,
}

// Hook describes one anchored QML snippet owned by Syncshell.
type Hook struct {
	ID     string `json:"id"`
	Path   string `json:"path"`
	Anchor string `json:"anchor"`
	Text   string `json:"text"`
}

// Compatibility models compatibility.json bundled inside the payload.
type Compatibility struct {
	SchemaVersion      int               `json:"schemaVersion"`
	Hooks              []Hook            `json:"hooks"`
	RequiredShellFiles []string          `json:"requiredShellFiles"`
	NativeAPISHA256    map[string]string `json:"nativeApiSHA256"`
	QtImports          []string          `json:"qtImports"`
}

// Receipt records the installed hooks and verified payload checksums.
type Receipt struct {
	Version   int               `json:"version"`
	Hooks     []Hook            `json:"hooks"`
	Checksums map[string]string `json:"checksums"`
}

// FileChange captures the before/after bytes and mode of one hooked file.
type FileChange struct {
	Path string
	Old  []byte
	New  []byte
	Mode fs.FileMode
}

// Plan is the validated, side-effect-free result of Prepare.
type Plan struct {
	Changes   []FileChange
	Receipt   *Receipt
	Installed bool
}

// TransactOptions configures optional test hooks for Transact.
type TransactOptions struct {
	// AfterHookWrite, if non-nil, runs after each hooked file is written
	// atomically (step is 1-based). Returning an error triggers rollback.
	AfterHookWrite func(step int, absPath string) error
}

type txRecord struct {
	Installed bool               `json:"installed"`
	Files     map[string]txEntry `json:"files"`
}

type txEntry struct {
	Old     string      `json:"old"`
	OldHash string      `json:"oldHash"`
	NewHash string      `json:"newHash"`
	Mode    fs.FileMode `json:"mode"`
}

// Digest returns the lowercase hex SHA-256 digest of data.
func Digest(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

// ReadCompatibility loads compatibility.json from dir.
func ReadCompatibility(dir string) (Compatibility, error) {
	var meta Compatibility
	return meta, readJSON(filepath.Join(dir, "compatibility.json"), &meta)
}

// RejectSymlinks fails if path or any of its parent directories is a symlink.
func RejectSymlinks(path string) error {
	for cur := filepath.Clean(path); ; {
		if info, err := os.Lstat(cur); err == nil && info.Mode()&os.ModeSymlink != 0 {
			return fmt.Errorf("Refusing linked path: %s", cur)
		}
		parent := filepath.Dir(cur)
		if parent == cur {
			return nil
		}
		cur = parent
	}
}

// RuntimePreflight checks required desktop commands and Qt 6 QML modules.
func RuntimePreflight(meta Compatibility) error {
	for _, cmd := range []string{"quickshell", "find", "mkdir", "xdg-open"} {
		if _, err := exec.LookPath(cmd); err != nil {
			return fmt.Errorf("Missing runtime command: %s", cmd)
		}
	}
	qtpaths, err := exec.LookPath("qtpaths6")
	if err != nil {
		qtpaths = "/usr/lib/qt6/bin/qtpaths"
	}
	out, err := exec.Command(qtpaths, "--query", "QT_INSTALL_QML").Output()
	if err != nil {
		return errors.New("Qt 6 qtpaths is required to check runtime imports")
	}
	qmlRoot := strings.TrimSpace(string(out))
	for _, mod := range meta.QtImports {
		if info, err := os.Stat(filepath.Join(qmlRoot, filepath.FromSlash(mod), "qmldir")); err != nil || info.IsDir() {
			return fmt.Errorf("Missing Qt runtime import: %s", mod)
		}
	}
	return nil
}

// VerifyPayload verifies every file under payloadDir against expected sums
// (or payloadDir/SHA256SUMS.json when expected is nil).
func VerifyPayload(payloadDir string, expected map[string]string) (map[string]string, error) {
	if err := RejectSymlinks(payloadDir); err != nil {
		return nil, err
	}
	recorded := expected
	if recorded == nil {
		if err := readJSON(filepath.Join(payloadDir, "SHA256SUMS.json"), &recorded); err != nil {
			return nil, err
		}
	}
	actual := make(map[string]string)
	err := filepath.WalkDir(payloadDir, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if err := RejectSymlinks(path); err != nil {
			return err
		}
		if d.IsDir() {
			return nil
		}
		if !d.Type().IsRegular() {
			return fmt.Errorf("Refusing non-regular file: %s", path)
		}
		rel, err := filepath.Rel(payloadDir, path)
		if err != nil {
			return err
		}
		slash := filepath.ToSlash(rel)
		if slash == ReceiptFile || slash == "SHA256SUMS.json" {
			return nil
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		actual[slash] = Digest(data)
		return nil
	})
	if err != nil {
		return nil, err
	}
	if !reflect.DeepEqual(actual, recorded) {
		var changed []string
		for k, v := range actual {
			if rv, ok := recorded[k]; !ok || rv != v {
				changed = append(changed, k)
			}
		}
		for k := range recorded {
			if _, ok := actual[k]; !ok {
				changed = append(changed, k)
			}
		}
		sort.Strings(changed)
		if len(changed) > 8 {
			changed = changed[:8]
		}
		return nil, fmt.Errorf("Payload checksum conflict: %s", strings.Join(changed, ", "))
	}
	return recorded, nil
}

// Prepare validates the target shell root, payload, and hook edits without
// mutating the filesystem.
func Prepare(root, payload string, remove bool) (Plan, error) {
	owned := filepath.Join(root, "syncshell")
	_, statErr := os.Lstat(owned)
	installed := statErr == nil

	var oldReceipt *Receipt
	if installed {
		rPath := filepath.Join(owned, ReceiptFile)
		if info, err := os.Stat(rPath); err != nil || info.IsDir() {
			return Plan{}, errors.New("Unowned syncshell directory collision")
		}
		var r Receipt
		if err := readJSON(rPath, &r); err != nil {
			return Plan{}, err
		}
		if _, err := VerifyPayload(owned, r.Checksums); err != nil {
			return Plan{}, err
		}
		ownedMeta, err := ReadCompatibility(owned)
		if err != nil {
			return Plan{}, err
		}
		if !reflect.DeepEqual(r.Hooks, ownedMeta.Hooks) {
			return Plan{}, errors.New("Installation receipt hooks do not match the owned metadata")
		}
		oldReceipt = &r
	} else if remove {
		return Plan{}, errors.New("Syncshell is not installed")
	}

	metaDir := payload
	if remove {
		metaDir = owned
	}
	meta, err := ReadCompatibility(metaDir)
	if err != nil {
		return Plan{}, err
	}

	var newSums map[string]string
	if !remove {
		if err := preflightTarget(root, meta); err != nil {
			return Plan{}, err
		}
		if newSums, err = VerifyPayload(payload, nil); err != nil {
			return Plan{}, err
		}
		var build struct {
			Architecture string `json:"architecture"`
		}
		if err := readJSON(filepath.Join(payload, "build.json"), &build); err != nil {
			return Plan{}, err
		}
		if build.Architecture != hostMachine() {
			return Plan{}, errors.New("Payload architecture does not match this host")
		}
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		cmd := exec.CommandContext(ctx, filepath.Join(payload, "bin", "syncshell-core"))
		var stderr bytes.Buffer
		cmd.Stderr = &stderr
		var exitErr *exec.ExitError
		if !errors.As(cmd.Run(), &exitErr) || exitErr.ExitCode() != 1 || !strings.Contains(stderr.String(), "expected probe, status") {
			return Plan{}, errors.New("Bundled Go core could not execute on this host")
		}
	}

	changeByPath := make(map[string]*FileChange)
	var order []string
	collect := func(hooks []Hook) error {
		for _, h := range hooks {
			if !allowedHookPaths[h.Path] {
				return errors.New("Unsupported integration hook path")
			}
			if _, ok := changeByPath[h.Path]; ok {
				continue
			}
			full := filepath.Join(root, filepath.FromSlash(h.Path))
			if err := RejectSymlinks(full); err != nil {
				return err
			}
			data, err := os.ReadFile(full)
			if err != nil {
				return err
			}
			info, err := os.Stat(full)
			if err != nil {
				return err
			}
			changeByPath[h.Path] = &FileChange{
				Path: h.Path,
				Old:  data,
				New:  append([]byte(nil), data...),
				Mode: info.Mode().Perm(),
			}
			order = append(order, h.Path)
		}
		return nil
	}
	if oldReceipt != nil {
		if err := collect(oldReceipt.Hooks); err != nil {
			return Plan{}, err
		}
	}
	if !remove {
		if err := collect(meta.Hooks); err != nil {
			return Plan{}, err
		}
	}

	if oldReceipt != nil {
		for i := len(oldReceipt.Hooks) - 1; i >= 0; i-- {
			h := oldReceipt.Hooks[i]
			c := changeByPath[h.Path]
			if c.New, err = transform(c.New, h, false); err != nil {
				return Plan{}, err
			}
		}
	}
	if !remove {
		for _, h := range meta.Hooks {
			c := changeByPath[h.Path]
			if c.New, err = transform(c.New, h, true); err != nil {
				return Plan{}, err
			}
		}
	}

	changes := make([]FileChange, 0, len(order))
	for _, p := range order {
		changes = append(changes, *changeByPath[p])
	}
	var receipt *Receipt
	if !remove {
		receipt = &Receipt{Version: 1, Hooks: meta.Hooks, Checksums: newSums}
	}
	return Plan{Changes: changes, Receipt: receipt, Installed: installed}, nil
}

// Recover reverts an interrupted transaction without overwriting post-crash
// edits.
func Recover(root string) error {
	tx := filepath.Join(root, TransactionDir)
	var rec txRecord
	if err := readJSON(filepath.Join(tx, "transaction.json"), &rec); err != nil {
		return err
	}
	if len(rec.Files) != len(allowedHookPaths) {
		return errors.New("Invalid recovery hook paths")
	}
	decoded := make(map[string][]byte, len(rec.Files))
	for rel, entry := range rec.Files {
		if !allowedHookPaths[rel] {
			return errors.New("Invalid recovery hook paths")
		}
		oldBytes, err := base64.StdEncoding.DecodeString(entry.Old)
		if err != nil || Digest(oldBytes) != entry.OldHash {
			return fmt.Errorf("Invalid recovery file checksum: %s", rel)
		}
		full := filepath.Join(root, filepath.FromSlash(rel))
		if err := RejectSymlinks(full); err != nil {
			return err
		}
		cur, err := os.ReadFile(full)
		if err != nil {
			return err
		}
		if h := Digest(cur); h != entry.OldHash && h != entry.NewHash {
			return fmt.Errorf("Recovery conflict; preserve and resolve edits in %s", rel)
		}
		decoded[rel] = oldBytes
	}

	owned := filepath.Join(root, "syncshell")
	if _, err := os.Lstat(owned); err == nil {
		if _, err := VerifyPayload(owned, nil); err != nil {
			return err
		}
	}
	prev := filepath.Join(tx, "previous")
	if _, err := os.Lstat(prev); err == nil {
		if _, err := VerifyPayload(prev, nil); err != nil {
			return err
		}
	}

	for rel, entry := range rec.Files {
		if err := writeAtomic(filepath.Join(root, filepath.FromSlash(rel)), decoded[rel], entry.Mode); err != nil {
			return err
		}
	}
	if _, err := os.Lstat(prev); err == nil {
		if err := os.RemoveAll(owned); err != nil {
			return err
		}
		if err := os.Rename(prev, owned); err != nil {
			return err
		}
	} else if !rec.Installed {
		if err := os.RemoveAll(owned); err != nil {
			return err
		}
	}
	return os.RemoveAll(tx)
}

// RecoverOrFinish cleans up a committed transaction or rolls back an
// interrupted one.
func RecoverOrFinish(root string) error {
	tx := filepath.Join(root, TransactionDir)
	if _, err := os.Stat(filepath.Join(tx, "committed")); err == nil {
		return os.RemoveAll(tx)
	}
	return Recover(root)
}

// Transact atomically installs, updates, or removes Syncshell under root,
// rolling back automatically if any step fails before commit.
func Transact(root, payload string, remove bool, opts TransactOptions) error {
	tx := filepath.Join(root, TransactionDir)
	if _, err := os.Lstat(tx); err == nil {
		return errors.New("Interrupted transaction exists; run recover before changing the installation")
	}
	plan, err := Prepare(root, payload, remove)
	if err != nil {
		return err
	}
	if err := os.Mkdir(tx, 0o700); err != nil {
		return err
	}

	rec := txRecord{Installed: plan.Installed, Files: make(map[string]txEntry, len(plan.Changes))}
	for _, c := range plan.Changes {
		rec.Files[c.Path] = txEntry{
			Old:     base64.StdEncoding.EncodeToString(c.Old),
			OldHash: Digest(c.Old),
			NewHash: Digest(c.New),
			Mode:    c.Mode,
		}
	}
	recBytes, err := json.Marshal(rec)
	if err != nil {
		return err
	}
	if err := writeAtomic(filepath.Join(tx, "transaction.json"), append(recBytes, '\n'), 0o600); err != nil {
		return err
	}

	applyErr := func() error {
		next := filepath.Join(tx, "next")
		if !remove {
			if err := copyTreeExactMode(payload, next); err != nil {
				return err
			}
			receiptBytes, err := json.MarshalIndent(plan.Receipt, "", "  ")
			if err != nil {
				return err
			}
			if err := writeAtomic(filepath.Join(next, ReceiptFile), append(receiptBytes, '\n'), 0o644); err != nil {
				return err
			}
			if _, err := VerifyPayload(next, nil); err != nil {
				return err
			}
		}
		owned := filepath.Join(root, "syncshell")
		if plan.Installed {
			if err := os.Rename(owned, filepath.Join(tx, "previous")); err != nil {
				return err
			}
		}
		if !remove {
			if err := os.Rename(next, owned); err != nil {
				return err
			}
		}
		for i, c := range plan.Changes {
			dst := filepath.Join(root, filepath.FromSlash(c.Path))
			if err := writeAtomic(dst, c.New, c.Mode); err != nil {
				return err
			}
			if opts.AfterHookWrite != nil {
				if err := opts.AfterHookWrite(i+1, dst); err != nil {
					return err
				}
			}
		}
		return writeAtomic(filepath.Join(tx, "committed"), []byte("complete\n"), 0o600)
	}()

	if applyErr != nil {
		if recErr := Recover(root); recErr != nil {
			return fmt.Errorf("%w (rollback failed: %v)", applyErr, recErr)
		}
		return applyErr
	}
	return os.RemoveAll(tx)
}

// CleanupProfile invokes the bundled syncshell-core profile-cleanup subcommand
// for the Illogical Impulse owner against configPath.
func CleanupProfile(ctx context.Context, bundleDir, configPath string) error {
	info, err := os.Stat(configPath)
	if !filepath.IsAbs(configPath) || err != nil || info.IsDir() {
		return errors.New("--config must name an existing absolute config.xml path")
	}
	ctx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()

	cmd := exec.CommandContext(ctx, filepath.Join(bundleDir, "bin", "syncshell-core"),
		"profile-cleanup", "--json", "--config", configPath,
		"--web-profile-authorized", "--web-profile-owner", "illogical-impulse",
		"--web-profile-bundle", filepath.Join(bundleDir, "webui"),
	)
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	runErr := cmd.Run()

	var res struct {
		OK    bool `json:"ok"`
		Error *struct {
			Message string `json:"message"`
		} `json:"error"`
	}
	if json.Unmarshal(bytes.TrimSpace(stdout.Bytes()), &res) == nil {
		if res.OK && runErr == nil {
			return nil
		}
		if res.Error != nil && res.Error.Message != "" {
			return errors.New(res.Error.Message)
		}
	}
	if errors.Is(ctx.Err(), context.DeadlineExceeded) {
		return errors.New("Cleanup timed out; no service was started or stopped")
	}
	if msg := strings.TrimSpace(stderr.String()); msg != "" {
		if strings.Contains(msg, "could not connect") || strings.Contains(msg, "connection refused") {
			return errors.New("Syncthing is unavailable; start or authorize the selected instance and retry")
		}
		return errors.New(msg)
	}
	return fmt.Errorf("Cleanup failed: %w", runErr)
}

func copyTreeExactMode(src, dst string) error {
	return filepath.WalkDir(src, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.Type()&os.ModeSymlink != 0 {
			return fmt.Errorf("Refusing linked path: %s", path)
		}
		rel, err := filepath.Rel(src, path)
		if err != nil {
			return err
		}
		target := filepath.Join(dst, rel)
		info, err := d.Info()
		if err != nil {
			return err
		}
		mode := info.Mode().Perm()
		if d.IsDir() {
			if err := os.MkdirAll(target, mode); err != nil {
				return err
			}
			return os.Chmod(target, mode)
		}
		if !d.Type().IsRegular() {
			return fmt.Errorf("Refusing non-regular file: %s", path)
		}
		in, err := os.Open(path)
		if err != nil {
			return err
		}
		defer in.Close()
		out, err := os.OpenFile(target, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
		if err != nil {
			return err
		}
		if _, err := io.Copy(out, in); err != nil {
			out.Close()
			return err
		}
		if err := out.Chmod(mode); err != nil {
			out.Close()
			return err
		}
		return out.Close()
	})
}

func preflightTarget(root string, meta Compatibility) error {
	if err := RejectSymlinks(root); err != nil {
		return err
	}
	if info, err := os.Stat(root); err != nil || !info.IsDir() || filepath.Clean(root) == "/" {
		return errors.New("Target must be an explicit existing ii shell root")
	}
	for rel, want := range meta.NativeAPISHA256 {
		full := filepath.Join(root, filepath.FromSlash(rel))
		if err := RejectSymlinks(full); err != nil {
			return err
		}
		if data, err := os.ReadFile(full); err != nil || Digest(data) != want {
			return fmt.Errorf("Unsupported or customized native API file; expected the pinned source: %s", rel)
		}
	}
	for _, rel := range meta.RequiredShellFiles {
		full := filepath.Join(root, filepath.FromSlash(rel))
		if err := RejectSymlinks(full); err != nil {
			return err
		}
		if info, err := os.Stat(full); err != nil || info.IsDir() {
			return fmt.Errorf("Required pinned shell dependency is missing: %s", rel)
		}
	}
	for _, rel := range []string{
		"services/Syncshell.qml",
		"modules/ii/bar/SyncshellIndicator.qml",
		"modules/ii/bar/SyncshellPopup.qml",
	} {
		if _, err := os.Lstat(filepath.Join(root, filepath.FromSlash(rel))); err == nil {
			return fmt.Errorf("Obsolete overlay collision: remove its exact owned hooks/files before installing: %s", rel)
		}
	}
	return nil
}

func transform(data []byte, h Hook, install bool) ([]byte, error) {
	text := string(data)
	block := "// syncshell begin " + h.ID + "\n" + h.Text + "// syncshell end " + h.ID + "\n"
	if install {
		if strings.Contains(text, "syncshell begin "+h.ID) {
			return nil, fmt.Errorf("Partial or duplicate hook: %s", h.ID)
		}
		if strings.Count(text, h.Anchor) != 1 {
			return nil, fmt.Errorf("Unsupported or edited hook context: %s", h.ID)
		}
		return []byte(strings.Replace(text, h.Anchor, block+h.Anchor, 1)), nil
	}
	if strings.Count(text, block) != 1 {
		return nil, fmt.Errorf("Owned hook was edited or removed: %s", h.ID)
	}
	return []byte(strings.Replace(text, block, "", 1)), nil
}

func writeAtomic(path string, data []byte, mode fs.FileMode) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".syncshell-write-*")
	if err != nil {
		return err
	}
	tmp := f.Name()
	if _, err := f.Write(data); err != nil {
		f.Close()
		os.Remove(tmp)
		return err
	}
	if err := f.Sync(); err != nil {
		f.Close()
		os.Remove(tmp)
		return err
	}
	if err := f.Chmod(mode); err != nil {
		f.Close()
		os.Remove(tmp)
		return err
	}
	if err := f.Close(); err != nil {
		os.Remove(tmp)
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		os.Remove(tmp)
		return err
	}
	return nil
}

func readJSON(path string, dst any) error {
	if err := RejectSymlinks(path); err != nil {
		return err
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	return json.Unmarshal(data, dst)
}

func hostMachine() string {
	switch runtime.GOARCH {
	case "amd64":
		return "x86_64"
	case "arm64":
		return "aarch64"
	default:
		return runtime.GOARCH
	}
}
