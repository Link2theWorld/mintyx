package panel

import (
	"context"
	"fmt"
	"net/http"
	"net/netip"
	"net/url"
	"strings"
	"unicode/utf8"
)

// A page of another site can point a name of its own at this server, or at 127.0.0.1 while the
// admin's computer forwards that to the panel through an SSH tunnel (DNS rebinding). The browser
// then takes the page for the panel's own: it sends the page's name as the Host and the Origin,
// and lets the page set X-Mintyx. A page cannot be served under an IP address or localhost,
// nor under a name that leads to this server, so a browser may only change things through the
// panel under those. Programs other than browsers send no Origin and are not asked.

// normalHost writes a host name the way browsers send it in Host and Origin, so that the
// spellings of one name compare equal: in lower case, without IPv6 brackets or a final dot,
// and an internationalised name in its ASCII form (xn--…). The settings may hold such a name
// as typed, in Unicode, so it is converted where names are compared, not where they are saved.
func normalHost(h string) string {
	h = strings.ToLower(strings.TrimSpace(h))
	if strings.HasPrefix(h, "[") && strings.HasSuffix(h, "]") {
		return h[1 : len(h)-1]
	}
	return asciiName(strings.TrimSuffix(fullStops.Replace(h), "."))
}

// fullStops are the ideographic, fullwidth and halfwidth full stops, which IDNA takes for the
// dot between labels.
var fullStops = strings.NewReplacer("\u3002", ".", "\uff0e", ".", "\uff61", ".")

// asciiName writes each label of a lowercased host name that is not ASCII as "xn--" and its
// Punycode, as IDNA does. Browsers also normalise a typed name to NFC first; a name stored
// in another form keeps characters no browser sends, so it matches nothing rather than too
// much. A label that cannot be written so stays as it is, with the same effect.
func asciiName(h string) string {
	if isASCII(h) {
		return h
	}
	labels := strings.Split(h, ".")
	for i, l := range labels {
		if isASCII(l) {
			continue
		}
		if p, ok := punycode(l); ok {
			labels[i] = "xn--" + p
		}
	}
	return strings.Join(labels, ".")
}

func isASCII(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] >= utf8.RuneSelf {
			return false
		}
	}
	return true
}

// punycode is label in Punycode (RFC 3492, section 6.3). It refuses labels of more than 63
// characters, which DNS has no room for anyway; that also keeps the sums far from overflowing.
func punycode(label string) (string, bool) {
	const base, tmin, tmax, skew, damp = 36, 1, 26, 38, 700
	runes := []rune(label)
	if len(runes) > 63 {
		return "", false
	}
	digit := func(d int) byte {
		if d < 26 {
			return byte('a' + d)
		}
		return byte('0' + d - 26)
	}
	adapt := func(delta, points int, first bool) int {
		if first {
			delta /= damp
		} else {
			delta /= 2
		}
		delta += delta / points
		k := 0
		for delta > (base-tmin)*tmax/2 {
			delta /= base - tmin
			k += base
		}
		return k + (base-tmin+1)*delta/(delta+skew)
	}

	out := make([]byte, 0, 2*len(label))
	for _, r := range runes {
		if r < utf8.RuneSelf {
			out = append(out, byte(r))
		}
	}
	basic := len(out)
	if basic > 0 {
		out = append(out, '-')
	}
	n, delta, bias := utf8.RuneSelf, 0, 72
	for h := basic; h < len(runes); {
		next := int(utf8.MaxRune) + 1
		for _, r := range runes {
			if c := int(r); c >= n && c < next {
				next = c
			}
		}
		delta += (next - n) * (h + 1)
		n = next
		for _, r := range runes {
			c := int(r)
			if c < n {
				delta++
			}
			if c != n {
				continue
			}
			q := delta
			for k := base; ; k += base {
				t := min(max(k-bias, tmin), tmax)
				if q < t {
					break
				}
				out = append(out, digit(t+(q-t)%(base-t)))
				q = (q - t) / (base - t)
			}
			out = append(out, digit(q))
			bias = adapt(delta, h+1, h == basic)
			delta = 0
			h++
		}
		delta++
		n++
	}
	return string(out), true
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
