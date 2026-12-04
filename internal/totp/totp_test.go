package totp

import (
	"encoding/base32"
	"net/url"
	"strings"
	"testing"
	"time"
)

// RFC 6238 appendix B, SHA-1, with the last six of its eight digits.
func TestRFC6238Vectors(t *testing.T) {
	secret := base32.StdEncoding.EncodeToString([]byte("12345678901234567890"))
	for unix, want := range map[int64]string{
		59: "287082", 1111111109: "081804", 1111111111: "050471", 1234567890: "005924", 2000000000: "279037", 20000000000: "353130",
	} {
		got, err := Code(secret, Step(time.Unix(unix, 0)))
		if err != nil || got != want {
			t.Errorf("code at %d = %q, %v; want %q", unix, got, err, want)
		}
	}
}

func TestVerifyTakesOneStepEitherWay(t *testing.T) {
	secret := NewSecret()
	if !Valid(secret) || len(secret) != 32 {
		t.Fatalf("secret %q", secret)
	}
	at := time.Unix(1_800_000_000, 0)
	now := Step(at)
	for _, d := range []int64{-1, 0, 1} {
		c, _ := Code(secret, now+d)
		if step, ok := Verify(secret, c[:3]+" "+c[3:], at); !ok || step != now+d {
			t.Errorf("code of step %+d: step %d, %v", d, step, ok)
		}
	}
	for _, d := range []int64{-2, 2} {
		c, _ := Code(secret, now+d)
		if _, ok := Verify(secret, c, at); ok {
			t.Errorf("code %+d steps away was taken", d)
		}
	}
	for _, bad := range []string{"", "12345", "1234567", "abcdef"} {
		if _, ok := Verify(secret, bad, at); ok {
			t.Errorf("%q was taken", bad)
		}
	}
	if _, ok := Verify("not base32!", "123456", at); ok || Valid("AAAA") {
		t.Error("a broken secret was used")
	}
}

func TestURI(t *testing.T) {
	u, err := url.Parse(URI("Mintyx", "admin user", "JBSWY3DPEHPK3PXP"))
	if err != nil {
		t.Fatal(err)
	}
	q := u.Query()
	if u.Scheme != "otpauth" || u.Host != "totp" || !strings.HasPrefix(u.Path, "/Mintyx:admin user") ||
		q.Get("secret") != "JBSWY3DPEHPK3PXP" || q.Get("issuer") != "Mintyx" || q.Get("digits") != "6" || q.Get("period") != "30" {
		t.Errorf("uri = %s", u)
	}
}
