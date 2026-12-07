package rdap

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"sync/atomic"
	"testing"
)

func TestLookupWithOtherFamilyBootstrapUnavailable(t *testing.T) {
	for _, tc := range []struct {
		name, ip, prefix, healthy, unavailable string
	}{
		{"IPv4", "192.0.2.10", "192.0.2.0/24", "/v4.json", "/v6.json"},
		{"IPv6", "2001:db8::10", "2001:db8::/32", "/v6.json", "/v4.json"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var unavailable atomic.Bool
			unavailable.Store(true)
			var healthyReads, registryReads atomic.Int32
			mux := http.NewServeMux()
			srv := httptest.NewTLSServer(mux)
			t.Cleanup(srv.Close)
			mux.HandleFunc(tc.healthy, func(w http.ResponseWriter, _ *http.Request) {
				healthyReads.Add(1)
				fmt.Fprintf(w, `{"services":[[["%s"],["%s/"]]]}`, tc.prefix, srv.URL)
			})
			mux.HandleFunc(tc.unavailable, func(w http.ResponseWriter, _ *http.Request) {
				if unavailable.Load() {
					w.WriteHeader(http.StatusServiceUnavailable)
					return
				}
				fmt.Fprint(w, `{"services":[]}`)
			})
			mux.HandleFunc("/ip/", func(w http.ResponseWriter, r *http.Request) {
				if strings.TrimPrefix(r.URL.Path, "/ip/") != tc.ip {
					http.NotFound(w, r)
					return
				}
				registryReads.Add(1)
				fmt.Fprint(w, `{"name":"Example Network","country":"JP"}`)
			})

			lookup := func() (string, error) {
				c := NewWith(srv.Client(), srv.URL+"/v4.json", srv.URL+"/v6.json")
				result, err := c.Lookup(context.Background(), netip.MustParseAddr(tc.ip))
				return result.Network, err
			}
			got, err := lookup()
			t.Logf("other family HTTP 503: lookup error=%v; healthy bootstrap requests=%d; registry requests=%d", err, healthyReads.Load(), registryReads.Load())
			unavailable.Store(false)
			control, controlErr := lookup()
			t.Logf("control with both bootstrap URLs up: network=%q; error=%v; registry requests=%d", control, controlErr, registryReads.Load())
			if controlErr != nil || control != "Example Network" {
				t.Fatalf("control lookup = %q, %v", control, controlErr)
			}
			if err != nil || got != control {
				t.Fatalf("lookup should still reach the healthy %s registry: %q, %v", tc.name, got, err)
			}
		})
	}
}
