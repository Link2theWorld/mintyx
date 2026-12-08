package panel

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/hex"
	"encoding/pem"
	"math/big"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/certfile"
)

func overTLS() reqOpt {
	return func(r *http.Request) { r.TLS = &tls.ConnectionState{HandshakeComplete: true} }
}

// writeCertPair writes a self-signed pair the way a renewal does, and returns the SHA-256 of
// the certificate as read back from the file.
func writeCertPair(t *testing.T, dir, name string) string {
	t.Helper()
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: name}, DNSNames: []string{name},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour)}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &k.PublicKey, k)
	if err != nil {
		t.Fatal(err)
	}
	keyDER, err := x509.MarshalPKCS8PrivateKey(k)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "key.pem"), pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: keyDER}), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "cert.pem"), pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}), 0o600); err != nil {
		t.Fatal(err)
	}
	raw, err := os.ReadFile(filepath.Join(dir, "cert.pem"))
	if err != nil {
		t.Fatal(err)
	}
	block, _ := pem.Decode(raw)
	sum := sha256.Sum256(block.Bytes)
	return hex.EncodeToString(sum[:])
}

func TestTLSFingerprint(t *testing.T) {
	body := func(t *testing.T, f *fixture, opts ...reqOpt) string {
		t.Helper()
		w := f.do("GET", "/api/tls", nil, opts...)
		expectStatus(t, w, http.StatusOK)
		return strings.TrimSpace(w.Body.String())
	}

	t.Run("plain HTTP panel", func(t *testing.T) {
		f := newFixture(t, nil)
		c := f.setup()
		if got := body(t, f, withCookie(c)); got != `{"fingerprint":null}` {
			t.Fatalf("body = %s", got)
		}
		// Even a request that arrived over TLS has nothing of the panel's to pin.
		if got := body(t, f, withCookie(c), overTLS()); got != `{"fingerprint":null}` {
			t.Fatalf("body over a proxy's TLS = %s", got)
		}
	})

	t.Run("panel terminates TLS", func(t *testing.T) {
		dir := t.TempDir()
		first := writeCertPair(t, dir, "panel.example")
		certs, err := certfile.New(filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem"))
		if err != nil {
			t.Fatal(err)
		}
		f := newFixture(t, func(c *Config) { c.TLS = certs })
		c := f.setup()
		if got := body(t, f, withCookie(c), overTLS()); got != `{"fingerprint":"`+first+`"}` {
			t.Fatalf("body = %s, want fingerprint %s", got, first)
		}

		// Reached some other way, the certificate the client sees is not the panel's.
		for name, opts := range map[string][]reqOpt{
			"plain HTTP":      {withCookie(c)},
			"forwarded":       {withCookie(c), overTLS(), withHeader("X-Forwarded-For", "203.0.113.9")},
			"RFC 7239 header": {withCookie(c), overTLS(), withHeader("Forwarded", "for=203.0.113.9;proto=https")},
		} {
			if got := body(t, f, opts...); got != `{"fingerprint":null}` {
				t.Errorf("%s: body = %s", name, got)
			}
		}

		// A renewed certificate is the one named from then on.
		renewed := writeCertPair(t, dir, "panel.example")
		if changed, err := certs.Reload(); err != nil || !changed {
			t.Fatalf("Reload = %v, %v", changed, err)
		}
		if got := body(t, f, withCookie(c), overTLS()); got != `{"fingerprint":"`+renewed+`"}` || renewed == first {
			t.Fatalf("after renewal body = %s, want fingerprint %s (was %s)", got, renewed, first)
		}

		// A read-only token may ask, as the Myntra client does; nobody else may.
		w := f.do("POST", "/api/tokens", map[string]string{"name": "Myntra", "scope": "read", "password": testPassword}, withCookie(c))
		expectStatus(t, w, http.StatusCreated)
		tok := decodeBody[tokenDTO](t, w).Token
		if got := body(t, f, bearer(tok), overTLS()); got != `{"fingerprint":"`+renewed+`"}` {
			t.Fatalf("with a token body = %s", got)
		}
		expectError(t, f.do("GET", "/api/tls", nil, overTLS()), http.StatusUnauthorized, codeUnauthorized, "")
	})
}
