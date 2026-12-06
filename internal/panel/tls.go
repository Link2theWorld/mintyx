package panel

import "net/http"

// getTLS names the certificate a client reaching the panel the way this request did should
// see, for the Myntra client to pin. Only a connection that ends at the panel's own TLS has
// one: over plain HTTP, or through a reverse proxy, the certificate is not the panel's.
func (s *Server) getTLS(w http.ResponseWriter, r *http.Request) {
	var fingerprint *string
	if s.cert != nil && r.TLS != nil && !viaProxy(r) {
		fp := s.cert.Fingerprint()
		fingerprint = &fp
	}
	writeJSON(w, http.StatusOK, map[string]any{"fingerprint": fingerprint})
}

// viaProxy is whether a proxy says it forwarded the request. A proxy that re-encrypts to the
// panel presents its own certificate, so the headers count even without -trust-proxy.
func viaProxy(r *http.Request) bool {
	for _, h := range []string{"Forwarded", "X-Forwarded-For", "X-Forwarded-Proto", "X-Forwarded-Host"} {
		if r.Header.Get(h) != "" {
			return true
		}
	}
	return false
}
