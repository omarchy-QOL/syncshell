// Command syncshell-ii manages Illogical Impulse hook installation, recovery,
// removal, and owned Web UI profile cleanup.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/omarchy-QOL/syncshell/tools/internal/iimanage"
)

const usageText = `usage:
  syncshell-ii check --target <ii-root> [--payload <dir>]
  syncshell-ii install|remove|recover --target <ii-root> --shell-stopped [--payload <dir>]
  syncshell-ii cleanup-profile --config <abs-config.xml> [--payload <dir>]
`

func main() {
	if err := run(context.Background(), os.Args[1:], os.Stdout); err != nil {
		fmt.Fprintln(os.Stderr, "syncshell:", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, args []string, stdout io.Writer) error {
	if len(args) == 0 {
		return errors.New("expected check, install, remove, recover, or cleanup-profile")
	}
	action := args[0]
	if action == "-h" || action == "--help" || action == "help" {
		_, err := io.WriteString(stdout, usageText)
		return err
	}
	bundle, err := defaultBundleDir()
	if err != nil {
		return err
	}

	fs := flag.NewFlagSet(action, flag.ContinueOnError)
	fs.SetOutput(io.Discard)
	payload := fs.String("payload", bundle, "Bundle directory")
	if action == "cleanup-profile" {
		config := fs.String("config", "", "Absolute path to Syncthing config.xml")
		if err := parseFlags(fs, args[1:], stdout); err != nil {
			if errors.Is(err, flag.ErrHelp) {
				return nil
			}
			return err
		}
		if err := iimanage.CleanupProfile(ctx, *payload, *config); err != nil {
			return err
		}
		fmt.Fprintln(stdout, "[ok] restored default UI and removed only Illogical Impulse profiles")
		return nil
	}

	switch action {
	case "check", "install", "remove", "recover":
	default:
		return fmt.Errorf("unknown action %q", action)
	}

	target := fs.String("target", "", "Illogical Impulse shell root")
	stopped := fs.Bool("shell-stopped", false, "Confirm ii is stopped")
	if err := parseFlags(fs, args[1:], stdout); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	if *target == "" {
		return errors.New("--target is required")
	}
	root, err := filepath.Abs(*target)
	if err != nil {
		return err
	}
	if err := iimanage.RejectSymlinks(root); err != nil {
		return err
	}
	if action != "check" && !*stopped {
		return errors.New("Stop ii first, then pass --shell-stopped; this tool never restarts your desktop")
	}

	if action == "recover" {
		if err := iimanage.RecoverOrFinish(root); err != nil {
			return err
		}
		fmt.Fprintln(stdout, "[ok]", action)
		return nil
	}
	if _, err := os.Lstat(filepath.Join(root, iimanage.TransactionDir)); err == nil {
		return errors.New("Interrupted transaction exists; run recover before changing the installation")
	}
	if action == "check" || action == "install" {
		meta, err := iimanage.ReadCompatibility(*payload)
		if err != nil {
			return err
		}
		if err := iimanage.RuntimePreflight(meta); err != nil {
			return err
		}
	}
	if action == "check" {
		if _, err := iimanage.Prepare(root, *payload, false); err != nil {
			return err
		}
	} else if err := iimanage.Transact(root, *payload, action == "remove", iimanage.TransactOptions{}); err != nil {
		return err
	}
	fmt.Fprintln(stdout, "[ok]", action)
	return nil
}

func parseFlags(fs *flag.FlagSet, args []string, stdout io.Writer) error {
	if err := fs.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			_, _ = io.WriteString(stdout, usageText)
		}
		return err
	}
	if fs.NArg() > 0 {
		return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
	}
	return nil
}

func defaultBundleDir() (string, error) {
	exe, err := os.Executable()
	if err != nil {
		return "", err
	}
	if resolved, err := filepath.EvalSymlinks(exe); err == nil {
		exe = resolved
	}
	dir := filepath.Dir(exe)
	if filepath.Base(dir) == "bin" {
		return filepath.Dir(dir), nil
	}
	return dir, nil
}
