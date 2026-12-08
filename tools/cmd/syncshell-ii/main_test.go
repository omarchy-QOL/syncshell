package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
)

func TestCLIHelpAndArgumentValidation(t *testing.T) {
	for _, args := range [][]string{{"-h"}, {"--help"}, {"check", "-h"}, {"cleanup-profile", "--help"}} {
		var out bytes.Buffer
		if err := run(context.Background(), args, &out); err != nil {
			t.Fatalf("run(%v) returned err: %v", args, err)
		}
		if !strings.Contains(out.String(), "usage:") {
			t.Fatalf("run(%v) output missing usage: %q", args, out.String())
		}
	}

	var out bytes.Buffer
	err := run(context.Background(), []string{"check", "--target", "/tmp/ii", "extra"}, &out)
	if err == nil || !strings.Contains(err.Error(), "unexpected arguments: extra") {
		t.Fatalf("expected unexpected arguments error, got %v", err)
	}

	err = run(context.Background(), []string{"check"}, &out)
	if err == nil || !strings.Contains(err.Error(), "--target is required") {
		t.Fatalf("expected --target error, got %v", err)
	}
}
