package systemduser

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestApplyHonorsCancellationDuringAServiceJob(t *testing.T) {
	directory := t.TempDir()
	started := filepath.Join(directory, "started")
	command := filepath.Join(directory, "systemctl")
	script := "#!/bin/sh\ntouch '" + started + "'\nexec sleep 60\n"
	if err := os.WriteFile(command, []byte(script), 0o700); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := make(chan error, 1)
	go func() { done <- (Controller{Command: command}).Apply(ctx, "syncthing.service", ActionStop) }()
	deadline := time.Now().Add(2 * time.Second)
	for {
		if _, err := os.Stat(started); err == nil {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("service command did not begin")
		}
		time.Sleep(time.Millisecond)
	}
	cancel()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("canceled service job reported success")
		}
	case <-time.After(time.Second):
		t.Fatal("service job did not honor cancellation")
	}
}

func TestApplyUsesExactAuthorizedUnit(t *testing.T) {
	directory := t.TempDir()
	record := filepath.Join(directory, "record")
	command := filepath.Join(directory, "systemctl")
	script := fmt.Sprintf("#!/bin/sh\nprintf '%%s\\n' \"$*\" >>%q\n", record)
	if err := os.WriteFile(command, []byte(script), 0o700); err != nil {
		t.Fatal(err)
	}
	controller := Controller{Command: command}
	for _, action := range []Action{ActionStart, ActionStop, ActionEnable, ActionDisable} {
		if err := controller.Apply(context.Background(), "syncthing.service", action); err != nil {
			t.Fatal(err)
		}
	}
	contents, err := os.ReadFile(record)
	if err != nil {
		t.Fatal(err)
	}
	for _, action := range []Action{ActionStart, ActionStop, ActionEnable, ActionDisable} {
		expected := "--user " + string(action) + " syncthing.service"
		if !strings.Contains(string(contents), expected) {
			t.Fatalf("missing invocation %q in %q", expected, contents)
		}
	}
	if err := controller.Apply(context.Background(), "../bad.service", ActionStart); err == nil {
		t.Fatal("invalid unit action succeeded")
	}
}

func TestProbeClassifications(t *testing.T) {
	config := filepath.Join(t.TempDir(), "config.xml")
	tests := []struct {
		name           string
		active         string
		online         bool
		automatic      bool
		bindingConfig  string
		execStart      string
		classification string
		canControl     bool
		canStart       bool
	}{
		{"managed", "active", true, true, "", "/usr/bin/syncthing serve",
			"managed", true, false},
		{"online inactive is external", "inactive", true, true, "", "/usr/bin/syncthing serve",
			"external", false, false},
		{"offline stopped candidate", "inactive", false, true, "", "/usr/bin/syncthing serve",
			"stopped-candidate", true, true},
		{"active API unavailable", "active", false, true, "", "/usr/bin/syncthing serve",
			"unit-active-api-unavailable", true, false},
		{"explicit matching config", "active", true, false, config,
			"/usr/bin/syncthing serve --config=" + filepath.Dir(config) +
				" --data=" + filepath.Dir(config), "managed", true, false},
		{"explicit mismatched invocation", "active", true, false, config,
			"/usr/bin/syncthing serve --config=/tmp/other --data=/tmp/other", "external", false, false},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			command := fakeSystemctl(t, test.active, test.execStart)
			state := (Controller{Command: command}).Probe(context.Background(),
				Binding{Authorized: true, Unit: "syncthing.service", ConfigPath: test.bindingConfig},
				Target{ConfigPath: config,
					Local: true, Automatic: test.automatic}, test.online)
			if state.Classification != test.classification || state.CanControl != test.canControl ||
				state.CanStart != test.canStart {
				t.Fatalf("unexpected state: %#v", state)
			}
		})
	}
}

func TestProbeDirectoryOptions(t *testing.T) {
	directory := t.TempDir()
	other := t.TempDir()
	for _, flag := range []string{
		"--home ", "--home=", "-H ", "-H=", "-H",
		"--config ", "--config=", "-C ", "-C=", "-C",
	} {
		for _, selected := range []string{directory, other} {
			matches := selected == directory
			t.Run(fmt.Sprintf("%q/matching=%t", flag, matches), func(t *testing.T) {
				invocation := "/usr/bin/syncthing serve " + flag + selected
				if strings.HasPrefix(flag, "--config") || strings.HasPrefix(flag, "-C") {
					invocation += " --data=" + selected
				}
				command := fakeSystemctl(t, "active", invocation)
				state := (Controller{Command: command}).Probe(context.Background(),
					Binding{Authorized: true, Unit: "syncthing.service"},
					Target{ConfigPath: filepath.Join(directory, "config.xml"),
						Local: true, Automatic: true}, true)
				classification := "external"
				if matches {
					classification = "managed"
				}
				if state.TargetMatch != matches || state.CanControl != matches ||
					state.Classification != classification {
					t.Fatalf("unexpected state: %#v", state)
				}
			})
		}
	}
}

func TestProbeRequiresExplicitAuthorityAndLocalTarget(t *testing.T) {
	missing := filepath.Join(t.TempDir(), "missing-systemctl")
	state := (Controller{Command: missing}).Probe(context.Background(),
		Binding{Unit: "syncthing.service"}, Target{Local: true, Automatic: true}, true)
	if state.CanControl || state.Error != "" || state.Authorized {
		t.Fatalf("unauthorized unit affected state: %#v", state)
	}

	command := fakeSystemctl(t, "active", "/usr/bin/syncthing serve")
	state = (Controller{Command: command}).Probe(context.Background(),
		Binding{Authorized: true, Unit: "syncthing.service"},
		Target{ConfigPath: "/tmp/config.xml",
			Local: false, Automatic: true}, true)
	if state.CanControl || state.TargetMatch || state.Classification != "external" {
		t.Fatalf("remote target gained lifecycle authority: %#v", state)
	}
}

func TestProbeRejectsInvalidUnit(t *testing.T) {
	state := (Controller{Command: filepath.Join(t.TempDir(), "missing")}).Probe(
		context.Background(), Binding{Authorized: true, Unit: "../syncthing.service"},
		Target{Local: true, Automatic: true}, false)
	if state.CanControl || state.Error != "" {
		t.Fatalf("invalid unit reached systemctl: %#v", state)
	}
}

func fakeSystemctl(t *testing.T, active, execStart string) string {
	t.Helper()
	return fakeSystemctlUnitFile(t, active, "enabled", execStart)
}

func fakeSystemctlUnitFile(t *testing.T, active, unitFile, execStart string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "systemctl")
	contents := "#!/bin/sh\n" +
		"printf '%s\\n' 'LoadState=loaded' 'ActiveState=" + active +
		"' 'UnitFileState=" + unitFile + "' 'FragmentPath=/usr/lib/systemd/user/syncthing.service' " +
		"'ExecStart=" + execStart + "' 'Environment='\n"
	if err := os.WriteFile(path, []byte(contents), 0o700); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestProbeTreatsLinkedUnitFilesAsDisabled(t *testing.T) {
	for raw, want := range map[string]string{
		"linked": "disabled", "linked-runtime": "disabled",
		"enabled": "enabled", "disabled": "disabled", "static": "static",
	} {
		command := fakeSystemctlUnitFile(t, "inactive", raw, "/usr/bin/syncthing serve")
		state := (Controller{Command: command}).Probe(context.Background(),
			Binding{Authorized: true, Unit: "syncthing.service"},
			Target{ConfigPath: "/tmp/config.xml", Local: true, Automatic: true}, false)
		if state.UnitFileState != want {
			t.Fatalf("unit-file state %q became %q, want %q", raw, state.UnitFileState, want)
		}
	}
}
