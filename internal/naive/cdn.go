package naive

import (
	"context"
	"net/http"
	"strings"
	"time"
)

// CDNHeaders are the response headers Caddy takes off the cover site's answers, as patterns for
// Caddy's header deletion: a trailing * matches every name that starts with the rest, in any
// case. A cover site behind a CDN answers with the CDN's headers, and a prober who gets them from
// an address the CDN does not own knows at once that the cover is reverse-proxied.
var CDNHeaders = []string{
	// Cloudflare: cf-ray, cf-cache-status and the rest, and what it adds for its own reporting,
	// prefetching and timing.
	"Cf-*", "Nel", "Report-To", "Reporting-Endpoints", "Expect-Ct", "Server-Timing", "Speculation-Rules",
	// An offer of HTTP/3, which this Caddy does not serve.
	"Alt-Svc",
	// The proxies on the way, reverse_proxy's own "1.1 Caddy" among them.
	"Via",
	// Caches: Fastly, Varnish, CloudFront, Akamai, Azure Front Door, Vercel, Netlify, bunny.net,
	// Sucuri.
	"X-Cache*", "X-Served-By", "X-Timer", "X-Varnish", "Fastly-*", "X-Fastly-*", "X-Amz-Cf-*",
	"Akamai-*", "X-Akamai-*", "X-Azure-Ref", "X-Msedge-Ref", "X-Vercel-*", "X-Nf-*", "Cdn-*", "X-Sucuri-*",
}

// serverHeader is what Caddy itself answers with, and so what the cover's answers carry too.
const serverHeader = "Caddy"

// coverHeaders is the handler that goes in front of the cover site's reverse_proxy. Its changes
// are deferred until the answer is written, after reverse_proxy has copied in the cover's headers
// and added its own Via, so they reach both.
func coverHeaders() obj {
	return obj{
		"handler": "headers",
		"response": obj{
			"deferred": true,
			"set":      obj{"Server": []string{serverHeader}},
			"delete":   CDNHeaders,
		},
	}
}

// DetectCDN says whether the headers of a cover site's answer show it is behind a CDN, and
// which one when they tell: name is "" for a CDN they do not name.
func DetectCDN(h http.Header) (name string, ok bool) {
	server := strings.ToLower(h.Get("Server"))
	via := strings.ToLower(strings.Join(h.Values("Via"), ","))
	has := func(prefix string) bool {
		for k := range h {
			if strings.HasPrefix(strings.ToLower(k), prefix) {
				return true
			}
		}
		return false
	}
	switch {
	case server == "cloudflare" || has("cf-"):
		return "Cloudflare", true
	case has("x-amz-cf-") || strings.Contains(via, "cloudfront"):
		return "CloudFront", true
	case has("fastly-") || has("x-fastly-") || strings.HasPrefix(h.Get("X-Served-By"), "cache-"):
		return "Fastly", true
	case has("akamai-") || has("x-akamai-") || strings.HasPrefix(server, "akamai"):
		return "Akamai", true
	case h.Get("X-Azure-Ref") != "" || h.Get("X-Msedge-Ref") != "":
		return "Azure Front Door", true
	case has("x-vercel-") || server == "vercel":
		return "Vercel", true
	case has("x-nf-") || server == "netlify":
		return "Netlify", true
	case h.Get("Cdn-Pullzone") != "" || h.Get("Cdn-Uid") != "" || strings.HasPrefix(server, "bunnycdn"):
		return "bunny.net", true
	case has("x-sucuri-"):
		return "Sucuri", true
	case via != "" || has("x-cache") || h.Get("X-Served-By") != "":
		return "", true
	}
	return "", false
}

// coverFetchTimeout bounds FetchCoverHeaders.
const coverFetchTimeout = 5 * time.Second

// FetchCoverHeaders asks the cover site at host for its homepage and returns the headers it
// answered with, the ones Caddy would pass on. A redirect is not followed.
func FetchCoverHeaders(ctx context.Context, host string) (http.Header, error) {
	ctx, cancel := context.WithTimeout(ctx, coverFetchTimeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://"+host+"/", nil)
	if err != nil {
		return nil, err
	}
	// No proxy from the environment: Caddy reaches the cover site directly, and so does this.
	tr := &http.Transport{ForceAttemptHTTP2: true}
	defer tr.CloseIdleConnections()
	client := &http.Client{
		Transport:     tr,
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	resp.Body.Close()
	return resp.Header, nil
}
