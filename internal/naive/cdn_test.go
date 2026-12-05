package naive

import (
	"net/http"
	"strings"
	"testing"
)

func header(pairs ...string) http.Header {
	h := http.Header{}
	for i := 0; i < len(pairs); i += 2 {
		h.Add(pairs[i], pairs[i+1])
	}
	return h
}

func TestDetectCDN(t *testing.T) {
	for _, tc := range []struct {
		name string
		h    http.Header
		cdn  string
		ok   bool
	}{
		{"cloudflare by server", header("Server", "cloudflare"), "Cloudflare", true},
		{"cloudflare by ray", header("Server", "nginx", "CF-RAY", "8abc-NRT"), "Cloudflare", true},
		{"cloudfront", header("X-Amz-Cf-Pop", "NRT57-P1", "Via", "1.1 abc.cloudfront.net (CloudFront)"), "CloudFront", true},
		{"cloudfront by via", header("Via", "1.1 abc.cloudfront.net (CloudFront)"), "CloudFront", true},
		{"fastly", header("X-Served-By", "cache-nrt-1234-NRT", "X-Cache", "HIT"), "Fastly", true},
		{"akamai", header("Server", "AkamaiGHost"), "Akamai", true},
		{"azure", header("X-Azure-Ref", "0abc"), "Azure Front Door", true},
		{"vercel", header("X-Vercel-Id", "hnd1::abc"), "Vercel", true},
		{"netlify", header("X-Nf-Request-Id", "01J"), "Netlify", true},
		{"netlify by cache-status", header("Cache-Status", `"Netlify Edge"; hit`), "Netlify", true},
		{"another cache by cache-status", header("Cache-Status", "ExampleCache; hit"), "", true},
		{"bunny", header("Server", "BunnyCDN-JP1-123", "CDN-PullZone", "1"), "bunny.net", true},
		{"some cache", header("Via", "1.1 varnish"), "", true},
		{"nginx cache", header("X-Cache-Status", "HIT"), "", true},
		{"plain origin", header("Server", "nginx", "Strict-Transport-Security", "max-age=1"), "", false},
		{"origin speaking http/3", header("Server", "nginx", "Alt-Svc", `h3=":443"`), "", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if cdn, ok := DetectCDN(tc.h); cdn != tc.cdn || ok != tc.ok {
				t.Errorf("DetectCDN = %q, %v; want %q, %v", cdn, ok, tc.cdn, tc.ok)
			}
		})
	}
}

// Every header DetectCDN goes by is one Caddy takes off, so the hint never claims more than is done.
func TestCDNHeadersCoverWhatDetectCDNSees(t *testing.T) {
	deleted := func(name string) bool {
		name = strings.ToLower(name)
		for _, p := range CDNHeaders {
			p = strings.ToLower(p)
			if prefix, ok := strings.CutSuffix(p, "*"); ok && strings.HasPrefix(name, prefix) || p == name {
				return true
			}
		}
		return false
	}
	for _, name := range []string{"Cf-Ray", "Cf-Cache-Status", "X-Amz-Cf-Pop", "X-Amz-Cf-Id", "Fastly-Debug-Digest",
		"X-Served-By", "X-Cache", "X-Cache-Hits", "X-Cache-Status", "Akamai-Grn", "X-Akamai-Transformed", "X-Azure-Ref",
		"X-Msedge-Ref", "X-Vercel-Id", "X-Vercel-Cache", "X-Nf-Request-Id", "Cdn-Pullzone", "Cdn-Uid", "X-Sucuri-Id",
		"Via", "Alt-Svc", "Nel", "Report-To", "Cache-Status"} {
		if !deleted(name) {
			t.Errorf("%s is not among CDNHeaders", name)
		}
	}
}

// The panel asks the cover site before the line is checked, so the question must not reach the
// server itself or its network, whatever the name resolves to.
func TestFetchCoverHeadersOnlyReachesPublicAddresses(t *testing.T) {
	for _, addr := range []string{"127.0.0.1:443", "[::1]:443", "10.1.2.3:443", "192.168.1.1:443", "172.16.0.1:443",
		"169.254.169.254:443", "100.64.0.1:443", "[fd00::1]:443", "[fe80::1]:443", "0.0.0.0:443", "[::ffff:127.0.0.1]:443"} {
		if err := publicOnly("tcp", addr, nil); err == nil {
			t.Errorf("publicOnly(%s) allowed it", addr)
		}
	}
	for _, addr := range []string{"93.184.215.14:443", "[2606:2800:21f:cb07:6820:80da:af6b:8b2c]:443"} {
		if err := publicOnly("tcp", addr, nil); err != nil {
			t.Errorf("publicOnly(%s) = %v, want it allowed", addr, err)
		}
	}
	if _, err := FetchCoverHeaders(t.Context(), "localhost"); err == nil || !strings.Contains(err.Error(), "not a public address") {
		t.Errorf("FetchCoverHeaders(localhost) = %v, want it refused", err)
	}
}
