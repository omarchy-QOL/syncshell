package session

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/omarchy-QOL/syncshell/core/internal/syncthing"
)

// An install after the session started must show on the next hydrate, as the
// panel's "install, then refresh" advice promises.
func TestInstallationFollowsPath(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("PATH", dir)
	if got := installation(syncthing.FindExecutable("")); got.Available {
		t.Fatalf("installation available before install: %+v", got)
	}
	binary := filepath.Join(dir, "syncthing")
	if err := os.WriteFile(binary, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	got := installation(syncthing.FindExecutable(""))
	if !got.Available || got.ExecutablePath != binary {
		t.Fatalf("installation after install = %+v, want %s", got, binary)
	}
}
