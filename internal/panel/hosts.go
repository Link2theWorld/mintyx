package panel

import (
	"context"
	"fmt"
	"net/http"
	"net/netip"
	"net/url"
	"strings"
)

// A page of another site can point a name of its own at this server, or at 127.0.0.1 while the
// admin's computer forwards that to the panel through an SSH tunnel (DNS rebinding). The browser
// then takes the page for the panel's own: it sends the page's name as the Host and the Origin,
// and lets the page set X-Mintyx. A page cannot be served under an IP address or localhost,
// nor under a name that leads to this server, so a browser may only change things through the
// panel under those. Programs other than browsers send no Origin and are not asked.

// normalHost lowercases a host name and drops IPv6 brackets and a final dot, so that the
// spellings of one name compare equal.
func normalHost(h string) string {
	h = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(h)), ".")
	if strings.HasPrefix(h, "[") && strings.HasSuffix(h, "]") {
		h = h[1 : len(h)-1]
	}
	return h
}

// hostMatches is whether host, normalised, is the name pattern gives: the name itself, or with
// a leading "*." any one label in its place, as in a certificate.
func hostMatches(pattern, host string) bool {
	pattern = normalHost(pattern)
	if parent, ok := strings.CutPrefix(pattern, "*."); ok {
		label, rest, found := strings.Cut(host, ".")
		return found && label != "" && rest == parent
	}
	return pattern != "" && pattern == host
}

// validHostPattern is what Config.AllowedHosts takes: a host name, optionally with a leading
// "*.", or an IP address.
func validHostPattern(p string) bool {
	p = normalHost(p)
	if _, err := netip.ParseAddr(p); err == nil {
		return true
	}
	return validHostname(strings.TrimPrefix(p, "*."))
}

// servesHost is whether browsers may reach the panel as host, a URL's host name: an IP address,
// localhost, a name in AllowedHosts or in the panel's certificate, or the public host or the
// subscription address's host the settings give.
func (s *Server) servesHost(ctx context.Context, host string) (bool, error) {
	host = normalHost(host)
	switch {
	case host == "":
		return false, nil
	case host == "localhost":
		return true, nil
	}
	if _, err := netip.ParseAddr(host); err == nil {
		return true, nil
	}
	for _, p := range s.allowedHosts {
		if hostMatches(p, host) {
			return true, nil
		}
	}
	if s.cert != nil {
		for _, p := range s.cert.DNSNames() {
			if hostMatches(p, host) {
				return true, nil
			}
		}
	}
	public, _, err := s.st.GetSetting(ctx, settingPublicHost)
	if err != nil {
		return false, err
	}
	if public != "" && normalHost(public) == host {
		return true, nil
	}
	base, _, err := s.st.GetSetting(ctx, settingSubBaseURL)
	if err != nil {
		return false, err
	}
	if u, err := url.Parse(base); base != "" && err == nil && normalHost(u.Hostname()) == host {
		return true, nil
	}
	return false, nil
}

// originServed lets through a request without an Origin, which no page sent, and one whose
// Origin names a host the panel serves; it answers any other itself. sameOrigin has already
// matched the Origin with the Host.
func (s *Server) originServed(w http.ResponseWriter, r *http.Request) bool {
	o := r.Header.Get("Origin")
	if o == "" {
		return true
	}
	var host string
	if u, err := url.Parse(o); err == nil {
		host = u.Hostname()
	}
	ok, err := s.servesHost(r.Context(), host)
	if err != nil {
		s.writeFail(w, err)
		return false
	}
	if !ok {
		writeErr(w, http.StatusForbidden, codeForbidden, fmt.Sprintf("the panel does not answer to %q; open it by its IP address "+
			"or through an SSH tunnel, or start it with -allowed-hosts naming this host", truncateRunes(host, 253)), "host")
	}
	return ok
}
