package main

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"core/cmd/repair/plan"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc/mgr"
)

func TestOnlyAServiceWithoutItsAppIsRemoved(t *testing.T) {
	if !windows.GetCurrentProcessToken().IsElevated() {
		t.Skip("registering a service needs an administrator")
	}
	manager, err := mgr.Connect()
	if err != nil {
		t.Fatal(err)
	}
	defer manager.Disconnect()
	for _, c := range []struct {
		name  string
		files []string
		stays bool
	}{
		{"folder deleted", nil, false},
		{"app deleted, program kept by the running service", []string{"program"}, false},
		{"both in place", []string{"program", "app"}, true},
	} {
		t.Run(c.name, func(t *testing.T) {
			edition := plan.Edition{Service: fmt.Sprintf("MyntraRepairTest%d", time.Now().UnixNano()), App: "App.exe"}
			folder := t.TempDir()
			paths := map[string]string{
				"program": filepath.Join(folder, edition.Service+".exe"),
				"app":     filepath.Join(folder, edition.App),
			}
			for _, file := range c.files {
				if err := os.WriteFile(paths[file], nil, 0o600); err != nil {
					t.Fatal(err)
				}
			}
			service, err := manager.CreateService(edition.Service, paths["program"], mgr.Config{}, "--owner-sid", "S-1-5-18")
			if err != nil {
				t.Fatal(err)
			}
			service.Close()
			if err := removeDeadHelper(manager, edition); err != nil {
				t.Error(err)
			}
			service, err = manager.OpenService(edition.Service)
			// Windows lets go of a deleted service a moment later.
			for end := time.Now().Add(5 * time.Second); err == nil && !c.stays && time.Now().Before(end); {
				service.Close()
				time.Sleep(50 * time.Millisecond)
				service, err = manager.OpenService(edition.Service)
			}
			if errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
				err = windows.ERROR_SERVICE_DOES_NOT_EXIST
			}
			if err == nil {
				defer service.Close()
				defer service.Delete()
			} else if !errors.Is(err, windows.ERROR_SERVICE_DOES_NOT_EXIST) {
				t.Fatal(err)
			}
			if stays := err == nil; stays != c.stays {
				t.Errorf("the service stays: %v, want %v", stays, c.stays)
			}
			if err := removeDeadHelper(manager, edition); err != nil {
				t.Errorf("a second run: %v", err)
			}
		})
	}
}

func TestSameFileSeesThroughTheSpellingOfAFolder(t *testing.T) {
	folder := filepath.Join(t.TempDir(), "Myntra Concord")
	if err := os.Mkdir(folder, 0o700); err != nil {
		t.Fatal(err)
	}
	if other := filepath.Join(filepath.Dir(folder), "MYNTRA CONCORD"); !sameFile(folder, other) {
		t.Errorf("%q and %q are one folder", folder, other)
	}
	if sameFile(folder, filepath.Dir(folder)) || sameFile(folder, folder+"-gone") {
		t.Error("two folders passed for one")
	}
}

func TestTheRunningTestIsFoundByItsImage(t *testing.T) {
	image, err := imageOf(uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	if !sameFile(image, exe) {
		t.Errorf("imageOf() = %q, want %q", image, exe)
	}
}
