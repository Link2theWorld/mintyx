package probe

import (
	"net/http"
	"strings"
)

// edgeHeaders are response headers only a public CDN's servers add, by the CDN that adds them.
// Checked against live sites and the CDNs' own documentation in December 2026.
var edgeHeaders = []struct{ header, cdn string }{
	{"Cf-Ray", "Cloudflare"},
	{"X-Amz-Cf-Id", "CloudFront"},
	{"Akamai-Grn", "Akamai"},
	{"X-Fastly-Request-Id", "Fastly"},
	{"X-Iinfo", "Imperva"},
	{"X-Vercel-Id", "Vercel"},
	{"X-Nf-Request-Id", "Netlify"},
	{"X-Pantheon-Styx-Hostname", "Pantheon"},
	{"X-Github-Request-Id", "GitHub Pages"},
	{"X-Azure-Ref", "Azure Front Door"},
	{"X-Sucuri-Id", "Sucuri"},
	{"X-Volterra-Location", "F5"},
	{"Eo-Log-Uuid", "Tencent EdgeOne"},
	{"X-Nws-Log-Uuid", "Tencent Cloud CDN"},
	{"Eagleid", "Alibaba Cloud CDN"},
	{"Cdn-Pullzone", "Bunny"},
	{"X-77-Pop", "CDN77"},
}

// edgeServers are the same for the Server and Via headers: a value containing the text names the CDN.
var edgeServers = []struct{ text, cdn string }{
	{"cloudflare", "Cloudflare"},
	{"cloudfront", "CloudFront"},
	{"akamai", "Akamai"},
	{"netlify", "Netlify"},
	{"vercel", "Vercel"},
	{"sucuri", "Sucuri"},
	{"volt-adc", "F5"},
	{"tencentedgeone", "Tencent EdgeOne"},
	{"bunnycdn", "Bunny"},
	{"cdn77", "CDN77"},
	{"keycdn", "KeyCDN"},
	{"ston edge", "GS CDN"},
}

// sharedEdge names the public CDN that answered with h, or "" when nothing in it points to one.
// A CDN serves many customers from one address, and the name asked for in the handshake picks
// between them. Asking for other names (see sharedFront) proves it, but only for a name that
// happens to be on the same part of the same CDN; the headers do not depend on that luck. A site
// on a server of its own that merely fetches its pages through a CDN is refused along with
// them, which costs one candidate.
func sharedEdge(h http.Header) string {
	for _, e := range edgeHeaders {
		if h.Get(e.header) != "" {
			return e.cdn
		}
	}
	// Fastly's caches name themselves cache-<airport><number>-<AIRPORT>.
	if strings.HasPrefix(h.Get("X-Served-By"), "cache-") {
		return "Fastly"
	}
	said := strings.ToLower(strings.Join(append(h.Values("Server"), h.Values("Via")...), "\n"))
	for _, e := range edgeServers {
		if strings.Contains(said, e.text) {
			return e.cdn
		}
	}
	return ""
}
