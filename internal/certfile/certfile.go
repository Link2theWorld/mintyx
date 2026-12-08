// Package certfile serves a TLS certificate from files that may be replaced while the program
// runs, as a Let's Encrypt client renewing it does: the new pair is picked up without a restart.
package certfile

import (
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/hex"
	"fmt"
	"os"
	"sync"
	"time"
)

// Reloader holds the certificate read from a certificate and key file.
type Reloader struct {
	certFile, keyFile string

	mu      sync.RWMutex
	cert    *tls.Certificate
	stamp   string // digest of the files when cert was read
	checked time.Time
	// Every is how often a handshake looks at the files again; 0 means every handshake.
	Every time.Duration
	now   func() time.Time
}

// New reads the pair once; a pair that cannot be read now is an error.
func New(certFile, keyFile string) (*Reloader, error) {
	r := &Reloader{certFile: certFile, keyFile: keyFile, Every: time.Minute, now: time.Now}
	if _, err := r.Reload(); err != nil {
		return nil, err
	}
	return r, nil
}

// stampNow is a digest of both files. Their sizes and times would not do: a renewed pair is
// often the same size, and file times can be coarser than two quick writes.
func (r *Reloader) stampNow() (string, error) {
	h := sha256.New()
	for _, f := range []string{r.certFile, r.keyFile} {
		b, err := os.ReadFile(f)
		if err != nil {
			return "", err
		}
		fmt.Fprintf(h, "%d:", len(b))
		h.Write(b)
	}
	return string(h.Sum(nil)), nil
}

// Reload reads the pair again and reports whether it changed. On an error, such as a renewal
// caught half-written, the certificate in use stays.
func (r *Reloader) Reload() (bool, error) {
	stamp, err := r.stampNow()
	if err != nil {
		return false, err
	}
	cert, err := tls.LoadX509KeyPair(r.certFile, r.keyFile)
	if err != nil {
		return false, err
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	changed := r.stamp != stamp
	r.cert, r.stamp, r.checked = &cert, stamp, r.now()
	return changed, nil
}

// maybeReload rereads the pair when the files changed since the last look, at most once per Every.
func (r *Reloader) maybeReload() {
	r.mu.RLock()
	due := r.now().Sub(r.checked) >= r.Every
	stamp := r.stamp
	r.mu.RUnlock()
	if !due {
		return
	}
	now, err := r.stampNow()
	r.mu.Lock()
	r.checked = r.now()
	r.mu.Unlock()
	if err == nil && now != stamp {
		_, _ = r.Reload()
	}
}

// GetCertificate is for tls.Config.
func (r *Reloader) GetCertificate(*tls.ClientHelloInfo) (*tls.Certificate, error) {
	r.maybeReload()
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.cert, nil
}

// Fingerprint is the SHA-256 of the leaf certificate a new connection would be served, as
// lowercase hex: what a client pinning the panel's certificate compares against.
func (r *Reloader) Fingerprint() string {
	c, _ := r.GetCertificate(nil)
	sum := sha256.Sum256(c.Certificate[0])
	return hex.EncodeToString(sum[:])
}

// DNSNames are the host names of the certificate a new connection would be served.
func (r *Reloader) DNSNames() []string {
	c, _ := r.GetCertificate(nil)
	leaf := c.Leaf
	if leaf == nil {
		var err error
		if leaf, err = x509.ParseCertificate(c.Certificate[0]); err != nil {
			return nil
		}
	}
	return leaf.DNSNames
}

// Config is a server TLS config serving the reloaded certificate.
func (r *Reloader) Config() *tls.Config {
	return &tls.Config{MinVersion: tls.VersionTLS12, GetCertificate: r.GetCertificate}
}
