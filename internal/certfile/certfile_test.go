package certfile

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
	"os"
	"path/filepath"
	"testing"
	"time"
)

func writePair(t *testing.T, dir, name string) {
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
	// Written as a renewal would be: the key first, the certificate last.
	if err := os.WriteFile(filepath.Join(dir, "key.pem"), pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: keyDER}), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "cert.pem"), pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}), 0o600); err != nil {
		t.Fatal(err)
	}
}

func served(t *testing.T, r *Reloader) string {
	t.Helper()
	c, err := r.GetCertificate(&tls.ClientHelloInfo{})
	if err != nil {
		t.Fatal(err)
	}
	leaf, err := x509.ParseCertificate(c.Certificate[0])
	if err != nil {
		t.Fatal(err)
	}
	return leaf.Subject.CommonName
}

func TestReloadsARenewedCertificate(t *testing.T) {
	dir := t.TempDir()
	writePair(t, dir, "old.example.com")
	r, err := New(filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem"))
	if err != nil {
		t.Fatal(err)
	}
	clock := time.Now()
	r.now = func() time.Time { return clock }
	if got := served(t, r); got != "old.example.com" {
		t.Fatalf("serving %s", got)
	}

	writePair(t, dir, "new.example.com")
	// Not looked at again until Every has passed.
	if got := served(t, r); got != "old.example.com" {
		t.Fatalf("serving %s before the next look", got)
	}
	clock = clock.Add(r.Every)
	if got := served(t, r); got != "new.example.com" {
		t.Fatalf("serving %s after the renewal", got)
	}

	// A broken file leaves the certificate in use.
	if err := os.WriteFile(filepath.Join(dir, "cert.pem"), []byte("half written"), 0o600); err != nil {
		t.Fatal(err)
	}
	if changed, err := r.Reload(); err == nil || changed {
		t.Fatalf("Reload of a broken file = %v, %v", changed, err)
	}
	clock = clock.Add(r.Every)
	if got := served(t, r); got != "new.example.com" {
		t.Fatalf("serving %s after a broken renewal", got)
	}
	writePair(t, dir, "again.example.com")
	if changed, err := r.Reload(); err != nil || !changed || served(t, r) != "again.example.com" {
		t.Fatalf("Reload = %v, %v", changed, err)
	}
}

func TestFingerprintFollowsTheServedLeaf(t *testing.T) {
	dir := t.TempDir()
	writePair(t, dir, "old.example.com")
	r, err := New(filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem"))
	if err != nil {
		t.Fatal(err)
	}
	leafSum := func() string {
		t.Helper()
		c, err := r.GetCertificate(&tls.ClientHelloInfo{})
		if err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(c.Certificate[0])
		return hex.EncodeToString(sum[:])
	}
	old := r.Fingerprint()
	if old != leafSum() || len(old) != 64 {
		t.Fatalf("Fingerprint = %q, want the leaf's SHA-256 %q", old, leafSum())
	}

	writePair(t, dir, "new.example.com")
	if _, err := r.Reload(); err != nil {
		t.Fatal(err)
	}
	if got := r.Fingerprint(); got == old || got != leafSum() {
		t.Fatalf("Fingerprint after a renewal = %q (was %q), want %q", got, old, leafSum())
	}
}

func TestNewRefusesAMissingPair(t *testing.T) {
	if _, err := New(filepath.Join(t.TempDir(), "cert.pem"), "key.pem"); err == nil {
		t.Fatal("a missing pair was accepted")
	}
}
