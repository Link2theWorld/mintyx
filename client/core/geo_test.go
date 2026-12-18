package core

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/metacubex/mihomo/component/geodata"
	"github.com/metacubex/mihomo/component/updater"
	"github.com/metacubex/mihomo/config"
)

func TestHandleUpdateGeoDataReturnsUnsupported(t *testing.T) {
	withEmptyHomeDir(t)
	for _, geoType := range []string{"MMDB", "ASN", "GEOIP", "GEOSITE", "NOPE"} {
		err := handleUpdateGeoData(GeoUpdateParams{Type: geoType})
		var methodErr *MethodError
		if !errors.As(err, &methodErr) || methodErr.Code != "not_implemented" {
			t.Errorf("handleUpdateGeoData(%q) = %v, want MethodError not_implemented", geoType, err)
		}
	}

	frame := handleMethodCall(&MethodCall{
		ID:        "geo-1",
		Method:    geoUpdateMethod,
		Arguments: json.RawMessage(`{"type":"MMDB"}`),
	})
	var resp MethodResponse
	if err := json.Unmarshal(frame, &resp); err != nil {
		t.Fatalf("unmarshal response: %v", err)
	}
	if resp.Error == nil || resp.Error.Code != "not_implemented" {
		t.Errorf("RPC response = %+v, want not_implemented error", resp)
	}
}

func TestGeoAutoUpdateStaysDisabled(t *testing.T) {
	stopped := 0
	previousStop := stopGeoUpdater
	stopGeoUpdater = func() { stopped++ }
	t.Cleanup(func() {
		stopGeoUpdater = previousStop
		updater.SetGeoAutoUpdate(false)
	})

	updater.SetGeoAutoUpdate(true)
	enabled := true
	interval := 12
	syncGeoUpdater(&enabled, &interval)
	if updater.GeoAutoUpdate() {
		t.Error("syncGeoUpdater enabled GeoAutoUpdate despite core override")
	}
	if stopped == 0 {
		t.Error("syncGeoUpdater did not stop the updater")
	}

	withCurrentConfig(t, &config.Config{General: &config.General{}, Controller: &config.Controller{}})
	if err := updateConfig(&UpdateParams{
		GeoAutoUpdate:     &enabled,
		GeoUpdateInterval: &interval,
		GeoXUrl:           map[string]string{"mmdb": "https://example.test/geoip.metadb"},
	}); err != nil {
		t.Fatalf("updateConfig: %v", err)
	}
	if updater.GeoAutoUpdate() {
		t.Error("updateConfig enabled GeoAutoUpdate from Flutter params")
	}
	if geodata.MmdbUrl() != "" {
		t.Errorf("MmdbUrl = %q, want empty", geodata.MmdbUrl())
	}
}

func TestLoadConfigDisablesGeoAutoUpdateAndUrls(t *testing.T) {
	withLockdown(t)
	withEmptyHomeDir(t)
	path := filepath.Join(t.TempDir(), "config.yaml")
	profile := `
mode: rule
geo-auto-update: true
geo-update-interval: 6
geox-url:
  mmdb: https://example.test/geoip.metadb
  geosite: https://example.test/geosite.dat
proxies:
  - {name: node-a, type: socks5, server: 192.0.2.1, port: 1080}
`
	if err := os.WriteFile(path, []byte(profile), 0o600); err != nil {
		t.Fatal(err)
	}
	cfg, err := loadConfig(path)
	if err != nil {
		t.Fatalf("loadConfig: %v", err)
	}
	if cfg.General.GeoAutoUpdate {
		t.Error("cfg.General.GeoAutoUpdate = true, want false")
	}
	if cfg.General.GeoXUrl != (config.GeoXUrl{}) {
		t.Errorf("cfg.General.GeoXUrl = %+v, want empty in lockdown", cfg.General.GeoXUrl)
	}
}
