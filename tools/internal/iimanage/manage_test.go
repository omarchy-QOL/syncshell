package iimanage

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

type fixture struct {
	root     string
	payload  string
	original map[string][]byte
}

func newFixture(t *testing.T) fixture {
	t.Helper()
	repoRoot, err := filepath.Abs(filepath.Join("..", "..", ".."))
	if err != nil {
		t.Fatal(err)
	}
	tmp := t.TempDir()
	root := filepath.Join(tmp, "ii")
	if err := os.MkdirAll(root, 0o755); err != nil {
		t.Fatal(err)
	}
	payload := filepath.Join(tmp, "payload")
	distPayload := filepath.Join(repoRoot, "dist", "illogical-impulse")
	if _, err := os.Stat(filepath.Join(distPayload, "compatibility.json")); err == nil {
		if err := os.CopyFS(payload, os.DirFS(distPayload)); err != nil {
			t.Fatal(err)
		}
	} else {
		buildMinimalPayload(t, repoRoot, payload)
	}

	meta, err := ReadCompatibility(payload)
	if err != nil {
		t.Fatal(err)
	}
	meta.NativeAPISHA256 = map[string]string{}
	metaBytes, _ := json.Marshal(meta)
	mustWrite(t, filepath.Join(payload, "compatibility.json"), metaBytes, 0o644)
	var sums map[string]string
	if err := readJSON(filepath.Join(payload, "SHA256SUMS.json"), &sums); err != nil {
		t.Fatal(err)
	}
	sums["compatibility.json"] = Digest(metaBytes)
	sumsBytes, _ := json.Marshal(sums)
	mustWrite(t, filepath.Join(payload, "SHA256SUMS.json"), sumsBytes, 0o644)

	for _, rel := range meta.RequiredShellFiles {
		mustWrite(t, filepath.Join(root, filepath.FromSlash(rel)), []byte("// native fixture\n"), 0o644)
	}
	for _, h := range meta.Hooks {
		full := filepath.Join(root, filepath.FromSlash(h.Path))
		cur, _ := os.ReadFile(full)
		mustWrite(t, full, append(cur, []byte(h.Anchor)...), 0o644)
	}
	orig := make(map[string][]byte)
	for _, h := range meta.Hooks {
		orig[h.Path] = mustRead(t, filepath.Join(root, filepath.FromSlash(h.Path)))
	}
	return fixture{root: root, payload: payload, original: orig}
}

func buildMinimalPayload(t *testing.T, repoRoot, payload string) {
	t.Helper()
	files := []struct {
		src, rel string
		mode     os.FileMode
	}{
		{filepath.Join(repoRoot, "integrations", "illogical-impulse", "compatibility.json"), "compatibility.json", 0o644},
		{filepath.Join(repoRoot, "hosts", "illogical-impulse", "IllogicalHost.qml"), "hosts/illogical-impulse/IllogicalHost.qml", 0o644},
		{filepath.Join(repoRoot, "bin", hostMachine(), "syncshell-core"), "bin/syncshell-core", 0o755},
	}
	sums := make(map[string]string)
	for _, f := range files {
		data := mustRead(t, f.src)
		mustWrite(t, filepath.Join(payload, filepath.FromSlash(f.rel)), data, f.mode)
		sums[f.rel] = Digest(data)
	}
	buildJSON, _ := json.Marshal(map[string]string{"architecture": hostMachine()})
	mustWrite(t, filepath.Join(payload, "build.json"), buildJSON, 0o644)
	sums["build.json"] = Digest(buildJSON)
	sumsJSON, _ := json.Marshal(sums)
	mustWrite(t, filepath.Join(payload, "SHA256SUMS.json"), sumsJSON, 0o644)
}

func mustRead(t *testing.T, path string) []byte {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return data
}

func mustWrite(t *testing.T, path string, data []byte, mode os.FileMode) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, data, mode); err != nil {
		t.Fatal(err)
	}
}

func assertErr(t *testing.T, err error, substr string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), substr) {
		t.Fatalf("got err = %v, want substring %q", err, substr)
	}
}

func (f fixture) install(t *testing.T) {
	t.Helper()
	if err := Transact(f.root, f.payload, false, TransactOptions{}); err != nil {
		t.Fatalf("install: %v", err)
	}
}

func TestInstallRepeatUpdateRemovePreserveCustomization(t *testing.T) {
	f := newFixture(t)
	f.install(t)
	f.install(t)
	shell := filepath.Join(f.root, "shell.qml")
	mustWrite(t, shell, append(mustRead(t, shell), []byte("// my unrelated customization\n")...), 0o644)
	f.install(t)
	if err := Transact(f.root, f.payload, true, TransactOptions{}); err != nil {
		t.Fatalf("remove: %v", err)
	}
	for rel, want := range f.original {
		if rel == "shell.qml" {
			want = append(append([]byte(nil), want...), []byte("// my unrelated customization\n")...)
		}
		if got := mustRead(t, filepath.Join(f.root, filepath.FromSlash(rel))); !bytes.Equal(got, want) {
			t.Fatalf("%s mismatch after remove", rel)
		}
	}
	for _, gone := range []string{"syncshell", TransactionDir} {
		if _, err := os.Stat(filepath.Join(f.root, gone)); !os.IsNotExist(err) {
			t.Fatalf("%s still exists after remove", gone)
		}
	}
}

func TestValidationAndConflictRejections(t *testing.T) {
	t.Run("unowned payload collision", func(t *testing.T) {
		f := newFixture(t)
		if err := os.Mkdir(filepath.Join(f.root, "syncshell"), 0o755); err != nil {
			t.Fatal(err)
		}
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "Unowned")
	})

	t.Run("hook edit rejected without change", func(t *testing.T) {
		f := newFixture(t)
		f.install(t)
		shell := filepath.Join(f.root, "shell.qml")
		edited := strings.Replace(string(mustRead(t, shell)), "Syncshell.IllogicalHost {}", "Syncshell.IllogicalHost { enabled: false }", 1)
		mustWrite(t, shell, []byte(edited), 0o644)
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "hook was edited")
		if string(mustRead(t, shell)) != edited {
			t.Fatal("failed install modified user-edited file")
		}
	})

	t.Run("owned file customization preserved as conflict", func(t *testing.T) {
		f := newFixture(t)
		f.install(t)
		target := filepath.Join(f.root, "syncshell", "hosts", "illogical-impulse", "IllogicalHost.qml")
		mustWrite(t, target, append(mustRead(t, target), []byte("// local changes\n")...), 0o644)
		assertErr(t, Transact(f.root, f.payload, true, TransactOptions{}), "checksum conflict")
		if !strings.HasSuffix(string(mustRead(t, target)), "// local changes\n") {
			t.Fatal("local change overwritten")
		}
	})

	t.Run("partial hook and symlink rejected", func(t *testing.T) {
		f := newFixture(t)
		shell := filepath.Join(f.root, "shell.qml")
		mustWrite(t, shell, append(mustRead(t, shell), []byte("// syncshell begin entry-0\n")...), 0o644)
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "Partial")
		if err := os.Remove(shell); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(filepath.Join(f.payload, "hosts", "illogical-impulse", "IllogicalHost.qml"), shell); err != nil {
			t.Fatal(err)
		}
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "linked")
	})

	t.Run("missing native dependency rejected on install but allowed on remove", func(t *testing.T) {
		f := newFixture(t)
		dep := filepath.Join(f.root, "modules", "waffle", "looks", "WTextField.qml")
		if err := os.Remove(dep); err != nil {
			t.Fatal(err)
		}
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "dependency is missing")

		f2 := newFixture(t)
		f2.install(t)
		if err := os.Remove(filepath.Join(f2.root, "modules", "waffle", "looks", "WTextField.qml")); err != nil {
			t.Fatal(err)
		}
		if err := Transact(f2.root, f2.payload, true, TransactOptions{}); err != nil {
			t.Fatalf("remove after upstream dep removal: %v", err)
		}
		if _, err := os.Stat(filepath.Join(f2.root, "syncshell")); !os.IsNotExist(err) {
			t.Fatal("syncshell directory still exists after remove")
		}
		for rel, want := range f2.original {
			if got := mustRead(t, filepath.Join(f2.root, filepath.FromSlash(rel))); !bytes.Equal(got, want) {
				t.Fatalf("%s mismatch after remove", rel)
			}
		}
	})

	t.Run("named pipe in payload rejected without hanging", func(t *testing.T) {
		f := newFixture(t)
		fifo := filepath.Join(f.payload, "trap.fifo")
		if err := syscall.Mkfifo(fifo, 0o600); err != nil {
			t.Fatal(err)
		}
		assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "non-regular file")
	})
}

func TestInstallPreservesExactModesRegardlessOfUmask(t *testing.T) {
	for _, tc := range []struct {
		name string
		mask int
	}{
		{"umask 000", 0o000},
		{"umask 077", 0o077},
	} {
		t.Run(tc.name, func(t *testing.T) {
			f := newFixture(t)
			if err := os.Chmod(filepath.Join(f.payload, "bin", "syncshell-core"), 0o755); err != nil {
				t.Fatal(err)
			}
			if err := os.Chmod(filepath.Join(f.payload, "compatibility.json"), 0o644); err != nil {
				t.Fatal(err)
			}
			old := syscall.Umask(tc.mask)
			defer syscall.Umask(old)
			f.install(t)

			coreInfo, err := os.Stat(filepath.Join(f.root, "syncshell", "bin", "syncshell-core"))
			if err != nil {
				t.Fatal(err)
			}
			if got := coreInfo.Mode().Perm(); got != 0o755 {
				t.Fatalf("syncshell-core mode = %04o, want 0755", got)
			}
			compatInfo, err := os.Stat(filepath.Join(f.root, "syncshell", "compatibility.json"))
			if err != nil {
				t.Fatal(err)
			}
			if got := compatInfo.Mode().Perm(); got != 0o644 {
				t.Fatalf("compatibility.json mode = %04o, want 0644", got)
			}
		})
	}
}

func TestRollbackOnHookWriteFailure(t *testing.T) {
	t.Run("update failure at each step restores previous installation", func(t *testing.T) {
		f := newFixture(t)
		f.install(t)
		receiptPath := filepath.Join(f.root, "syncshell", ReceiptFile)
		origReceipt := mustRead(t, receiptPath)
		for step := 1; step <= 4; step++ {
			failStep := step
			err := Transact(f.root, f.payload, false, TransactOptions{
				AfterHookWrite: func(s int, _ string) error {
					if s == failStep {
						return errors.New("Injected installation failure")
					}
					return nil
				},
			})
			assertErr(t, err, "Injected")
			if !bytes.Equal(mustRead(t, receiptPath), origReceipt) {
				t.Fatalf("step %d: receipt changed after rollback", step)
			}
			if _, err := Prepare(f.root, f.payload, false); err != nil {
				t.Fatalf("step %d: prepare after rollback: %v", step, err)
			}
			if _, err := os.Stat(filepath.Join(f.root, TransactionDir)); !os.IsNotExist(err) {
				t.Fatalf("step %d: transaction dir remains after rollback", step)
			}
		}
	})

	t.Run("first install failure removes owned payload", func(t *testing.T) {
		f := newFixture(t)
		err := Transact(f.root, f.payload, false, TransactOptions{
			AfterHookWrite: func(step int, _ string) error {
				if step == 2 {
					return errors.New("Injected installation failure")
				}
				return nil
			},
		})
		assertErr(t, err, "Injected")
		if _, err := os.Stat(filepath.Join(f.root, "syncshell")); !os.IsNotExist(err) {
			t.Fatal("owned payload remained after rollback")
		}
		for rel, want := range f.original {
			if !bytes.Equal(mustRead(t, filepath.Join(f.root, filepath.FromSlash(rel))), want) {
				t.Fatalf("%s mismatch after rollback", rel)
			}
		}
	})
}

func TestCrashHelper(t *testing.T) {
	root, payload := os.Getenv("SYNCSHELL_TEST_CRASH_ROOT"), os.Getenv("SYNCSHELL_TEST_CRASH_PAYLOAD")
	if root == "" || payload == "" {
		return
	}
	_ = Transact(root, payload, false, TransactOptions{
		AfterHookWrite: func(_ int, absPath string) error {
			if absPath == filepath.Join(root, "shell.qml") {
				os.Exit(77)
			}
			return nil
		},
	})
}

func TestCrashRecoveryPreservesInstallationAndDetectsNewEdits(t *testing.T) {
	f := newFixture(t)
	f.install(t)
	beforeCrash := make(map[string][]byte)
	for rel := range f.original {
		beforeCrash[rel] = mustRead(t, filepath.Join(f.root, filepath.FromSlash(rel)))
	}

	cmd := exec.Command(os.Args[0], "-test.run=^TestCrashHelper$")
	cmd.Env = append(os.Environ(), "SYNCSHELL_TEST_CRASH_ROOT="+f.root, "SYNCSHELL_TEST_CRASH_PAYLOAD="+f.payload)
	var exitErr *exec.ExitError
	if !errors.As(cmd.Run(), &exitErr) || exitErr.ExitCode() != 77 {
		t.Fatal("expected crash child exit code 77")
	}

	assertErr(t, Transact(f.root, f.payload, false, TransactOptions{}), "Interrupted transaction")

	shell := filepath.Join(f.root, "shell.qml")
	previous := mustRead(t, shell)
	mustWrite(t, shell, append(append([]byte(nil), previous...), []byte("// customization after crash\n")...), 0o644)
	assertErr(t, Recover(f.root), "Recovery conflict")
	if !strings.HasSuffix(string(mustRead(t, shell)), "// customization after crash\n") {
		t.Fatal("post-crash edit overwritten")
	}

	mustWrite(t, shell, previous, 0o644)
	if err := Recover(f.root); err != nil {
		t.Fatalf("Recover: %v", err)
	}
	for rel, want := range beforeCrash {
		if !bytes.Equal(mustRead(t, filepath.Join(f.root, filepath.FromSlash(rel))), want) {
			t.Fatalf("%s mismatch after recovery", rel)
		}
	}
	if _, err := Prepare(f.root, f.payload, false); err != nil {
		t.Fatalf("Prepare after recovery: %v", err)
	}
	if _, err := os.Stat(filepath.Join(f.root, TransactionDir)); !os.IsNotExist(err) {
		t.Fatal("transaction dir remains after recovery")
	}
}
