package localui

import (
	"net/http"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/deploy"
	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

func TestRepairOnlyOpenPanel(t *testing.T) {
	for _, tc := range []struct{ name, listen string }{
		{"default", deploy.PanelAddr},
		{"custom", "127.0.0.1:9090"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var bundle deploy.PairingBundle
			f := newFixtureWith(t, func(cfg *Config) {
				cfg.Myntra = func() deploy.PairMyntraOptions {
					return fakeMyntraInbox(t, func(b deploy.PairingBundle) { bundle = b })
				}
			})
			v := deploytest.New(t)
			if conn := f.reconnectDeployed(v); !conn.Deployed {
				t.Fatal("deployed panel was not detected")
			}
			v.SetPanelListenAddr(tc.listen)
			resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "skipVisitor": true})
			resp.Body.Close()
			if resp.StatusCode != http.StatusAccepted {
				t.Fatalf("re-pair = HTTP %d", resp.StatusCode)
			}
			expectMyntra(t, f.waitForDeploy(), true, 0)
			if bundle.Panel.Address != tc.listen {
				t.Fatalf("pairing used %s, want %s", bundle.Panel.Address, tc.listen)
			}
			t.Logf("re-pair succeeded, using panel at %s", bundle.Panel.Address)
			resp = f.do("POST", "/api/tunnel", nil)
			if resp.StatusCode != http.StatusOK {
				resp.Body.Close()
				t.Fatalf("Open Panel endpoint = HTTP %d", resp.StatusCode)
			}
			link := decodeBody[struct{ URL string }](t, resp).URL
			page, err := (&http.Client{Timeout: 2 * time.Second}).Get(link + "api/session")
			if err != nil {
				t.Fatalf("Open Panel returned HTTP 200 but its URL cannot reach the panel: %v", err)
			}
			page.Body.Close()
			if page.StatusCode != http.StatusOK {
				t.Fatalf("Open Panel /api/session = HTTP %d", page.StatusCode)
			}
			t.Logf("Open Panel /api/session = HTTP %d", page.StatusCode)
		})
	}
}
