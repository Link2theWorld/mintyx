package naive

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestCertificatesFollowTheFiles(t *testing.T) {
	dir := t.TempDir()
	l := line(5, 8443, 20005)
	l.Naive.CertFile, l.Naive.KeyFile = filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem")
	os.WriteFile(l.Naive.CertFile, []byte("cert"), 0o644)
	os.WriteFile(l.Naive.KeyFile, []byte("key"), 0o600)
	off := line(6, 9443, 20006)
	off.Enabled = false

	first := Certificates([]model.Line{l, off})
	if first == "" || Certificates([]model.Line{off, l}) != first {
		t.Fatalf("fingerprint %q, want a stable one", first)
	}
	os.WriteFile(l.Naive.KeyFile, []byte("renewed key"), 0o600)
	renewed := Certificates([]model.Line{l})
	if renewed == first {
		t.Fatal("a renewed key gave the same fingerprint")
	}
	os.Remove(l.Naive.CertFile)
	if gone := Certificates([]model.Line{l}); gone == renewed || gone == "" {
		t.Fatalf("a missing certificate gave %q", gone)
	}
	if Certificates([]model.Line{off}) != "" {
		t.Fatal("a disabled line was fingerprinted")
	}
}
