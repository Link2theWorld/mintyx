// Package totp makes and checks the six-digit codes of RFC 6238 (TOTP: HMAC-SHA1, 30-second
// steps), the kind every authenticator app shows.
package totp

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1"
	"crypto/subtle"
	"encoding/base32"
	"encoding/binary"
	"fmt"
	"net/url"
	"strings"
	"time"
)

const (
	// Period is how long one code lasts.
	Period = 30 * time.Second
	digits = 6
)

var encoding = base32.StdEncoding.WithPadding(base32.NoPadding)

// NewSecret returns a random 160-bit key in base32, as authenticator apps take it.
func NewSecret() string {
	var b [20]byte
	_, _ = rand.Read(b[:])
	return encoding.EncodeToString(b[:])
}

// Valid says whether secret is a base32 key this package can use.
func Valid(secret string) bool {
	_, err := decode(secret)
	return err == nil
}

func decode(secret string) ([]byte, error) {
	key, err := encoding.DecodeString(strings.ToUpper(strings.TrimRight(strings.ReplaceAll(secret, " ", ""), "=")))
	if err != nil || len(key) < 10 {
		return nil, fmt.Errorf("totp: not a base32 key of at least 80 bits")
	}
	return key, nil
}

// Step is the number of the 30-second step t falls in.
func Step(t time.Time) int64 { return t.Unix() / int64(Period/time.Second) }

// Code is the code for step.
func Code(secret string, step int64) (string, error) {
	key, err := decode(secret)
	if err != nil {
		return "", err
	}
	return code(key, step), nil
}

func code(key []byte, step int64) string {
	var msg [8]byte
	binary.BigEndian.PutUint64(msg[:], uint64(step))
	m := hmac.New(sha1.New, key)
	m.Write(msg[:])
	sum := m.Sum(nil)
	off := sum[len(sum)-1] & 0x0f
	n := binary.BigEndian.Uint32(sum[off:off+4]) & 0x7fffffff
	return fmt.Sprintf("%0*d", digits, n%1_000_000)
}

// Verify checks a code typed at time t, also taking the step before and after for a clock that
// is a little off. It returns the step the code belongs to, which a caller keeps to refuse the
// same code twice.
func Verify(secret, typed string, t time.Time) (int64, bool) {
	key, err := decode(secret)
	if err != nil {
		return 0, false
	}
	typed = strings.ReplaceAll(strings.TrimSpace(typed), " ", "")
	if len(typed) != digits {
		return 0, false
	}
	now := Step(t)
	for _, step := range []int64{now, now - 1, now + 1} {
		if subtle.ConstantTimeCompare([]byte(code(key, step)), []byte(typed)) == 1 {
			return step, true
		}
	}
	return 0, false
}

// URI is the otpauth:// address an authenticator app reads from a QR code.
func URI(issuer, account, secret string) string {
	q := url.Values{}
	q.Set("secret", secret)
	q.Set("issuer", issuer)
	q.Set("algorithm", "SHA1")
	q.Set("digits", fmt.Sprint(digits))
	q.Set("period", fmt.Sprint(int(Period/time.Second)))
	label := url.PathEscape(issuer) + ":" + url.PathEscape(account)
	return "otpauth://totp/" + label + "?" + q.Encode()
}
