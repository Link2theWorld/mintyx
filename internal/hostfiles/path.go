package hostfiles

import (
	"path"
	"strings"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

// A name is any bytes to Linux, while JSON carries only Unicode. A byte that is no part of valid
// UTF-8 travels as the private-use character escapeFirst + (byte - 0x80); a name that really has
// one of those characters gets its bytes escaped too, so every name comes back as it was.
const (
	escapeFirst = 0xEF80
	escapeLast  = 0xEFFF
)

func isEscape(r rune) bool { return r >= escapeFirst && r <= escapeLast }

// Escape writes a name or path of this host for the client.
func Escape(raw string) string {
	if utf8.ValidString(raw) && !strings.ContainsFunc(raw, isEscape) {
		return raw
	}
	var b strings.Builder
	for i := 0; i < len(raw); {
		r, n := utf8.DecodeRuneInString(raw[i:])
		if r == utf8.RuneError && n == 1 || isEscape(r) {
			for _, c := range []byte(raw[i : i+n]) {
				b.WriteRune(escapeFirst + rune(c) - 0x80)
			}
		} else {
			b.WriteString(raw[i : i+n])
		}
		i += n
	}
	return b.String()
}

func unescape(s string) string {
	if !strings.ContainsFunc(s, isEscape) {
		return s
	}
	var b strings.Builder
	for i := 0; i < len(s); {
		r, n := utf8.DecodeRuneInString(s[i:])
		if isEscape(r) {
			b.WriteByte(byte(r - escapeFirst + 0x80))
		} else {
			b.WriteString(s[i : i+n])
		}
		i += n
	}
	return b.String()
}

// Clean reads a path a request carries in field.
func Clean(field, p string) (string, error) {
	if p == "" || p[0] != '/' || strings.ContainsRune(p, 0) || len(p) > maxPath {
		return "", &hostapps.InvalidError{Field: field, Msg: "an absolute path"}
	}
	return path.Clean(unescape(p)), nil
}
