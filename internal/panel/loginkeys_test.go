package panel

import (
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"net/http"
	"net/http/httptest"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

type testLoginKey struct {
	ed  ed25519.PrivateKey
	p   *ecdsa.PrivateKey
	pub string
}

func newEd25519LoginKey(t *testing.T) testLoginKey {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return testLoginKey{ed: priv, pub: base64.StdEncoding.EncodeToString(pub)}
}

func newP256LoginKey(t *testing.T) testLoginKey {
	t.Helper()
	priv, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	pub, err := priv.PublicKey.Bytes()
	if err != nil {
		t.Fatal(err)
	}
	return testLoginKey{p: priv, pub: base64.StdEncoding.EncodeToString(pub)}
}

func (k testLoginKey) sign(t *testing.T, challenge string) string {
	t.Helper()
	msg := []byte(loginKeyMessage + challenge)
	if k.ed != nil {
		return base64.StdEncoding.EncodeToString(ed25519.Sign(k.ed, msg))
	}
	digest := sha256.Sum256(msg)
	sig, err := ecdsa.SignASN1(rand.Reader, k.p, digest[:])
	if err != nil {
		t.Fatal(err)
	}
	return base64.StdEncoding.EncodeToString(sig)
}

func (k testLoginKey) input(name, scope string) map[string]any {
	algorithm, hardware := "ed25519", false
	if k.p != nil {
		algorithm, hardware = "p256", true
	}
	return map[string]any{"name": name, "algorithm": algorithm, "hardware": hardware, "scope": scope, "publicKey": k.pub,
		"password": testPassword}
}

func (f *fixture) keyChallenge() string {
	f.t.Helper()
	w := f.do("POST", "/api/login/key/challenge", nil)
	expectStatus(f.t, w, http.StatusOK)
	return decodeBody[map[string]string](f.t, w)["challenge"]
}

func (f *fixture) loginWithKey(k testLoginKey) *http.Cookie {
	f.t.Helper()
	ch := f.keyChallenge()
	w := f.do("POST", "/api/login/key", map[string]string{"publicKey": k.pub, "challenge": ch, "signature": k.sign(f.t, ch)})
	expectStatus(f.t, w, http.StatusOK)
	return sessionCookieOf(f.t, w)
}

func (f *fixture) writeToken(c *http.Cookie, name string, pairing bool) tokenDTO {
	f.t.Helper()
	w := f.do("POST", "/api/tokens", map[string]any{"name": name, "scope": "write", "pairing": pairing, "password": testPassword}, withCookie(c))
	expectStatus(f.t, w, http.StatusCreated)
	return decodeBody[tokenDTO](f.t, w)
}

func TestExchangeTokenForLoginKeys(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	tok := f.writeToken(c, "Myntra", true)
	soft, hard := newEd25519LoginKey(t), newP256LoginKey(t)

	w := f.do("POST", "/api/login-keys/exchange", map[string]any{"keys": []any{soft.input("Mac", "read"), hard.input("Mac hardware", "write")}},
		bearer(tok.Token), noMintyx())
	expectStatus(t, w, http.StatusCreated)
	got := decodeBody[[]loginKeyDTO](t, w)
	if len(got) != 2 || got[0].Scope != "read" || got[0].Hardware || !got[1].Hardware || got[1].Algorithm != "p256" {
		t.Fatalf("exchanged keys = %+v", got)
	}
	expectError(t, f.do("GET", "/api/lines", nil, bearer(tok.Token)), http.StatusUnauthorized, codeUnauthorized, "")

	keys := decodeBody[[]loginKeyDTO](t, f.do("GET", "/api/login-keys", nil, withCookie(c)))
	if len(keys) != 2 {
		t.Fatalf("login keys after exchange = %+v", keys)
	}
}

// A device finds its own keys by their public key, as the panel stores it.
func TestLoginKeysShowTheirPublicKey(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	soft, hard := newEd25519LoginKey(t), newP256LoginKey(t)
	// Standard base64 decoding skips a line break; the key comes back as stored, without it.
	in := soft.input("Mac", "read")
	in["publicKey"] = soft.pub[:20] + "\n" + soft.pub[20:]
	w := f.do("POST", "/api/login-keys", in, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if got := decodeBody[loginKeyDTO](t, w).PublicKey; got != soft.pub {
		t.Fatalf("added key's publicKey = %q, want %q", got, soft.pub)
	}
	tok := f.writeToken(c, "Myntra", true)
	w = f.do("POST", "/api/login-keys/exchange", map[string]any{"keys": []any{hard.input("Mac hardware", "write")}},
		bearer(tok.Token), noMintyx())
	expectStatus(t, w, http.StatusCreated)
	if got := decodeBody[[]loginKeyDTO](t, w); len(got) != 1 || got[0].PublicKey != hard.pub {
		t.Fatalf("exchanged keys = %+v, want publicKey %q", got, hard.pub)
	}

	w = f.do("GET", "/api/login-keys", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if !strings.Contains(w.Body.String(), `"publicKey":"`+soft.pub+`"`) {
		t.Fatalf("login keys = %s, want %q among them", w.Body.String(), soft.pub)
	}
	var got []string
	for _, k := range decodeBody[[]loginKeyDTO](t, w) {
		got = append(got, k.PublicKey)
	}
	if want := []string{soft.pub, hard.pub}; !slices.Equal(got, want) {
		t.Fatalf("login keys' publicKey = %q, want %q", got, want)
	}
}

func TestExchangeRefusesSessionsAndReadTokens(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	body := map[string]any{"keys": []any{k.input("Mac", "write")}}
	expectError(t, f.do("POST", "/api/login-keys/exchange", body, withCookie(c)), http.StatusForbidden, codeForbidden, "")

	w := f.do("POST", "/api/tokens", map[string]string{"name": "watch", "scope": "read", "password": testPassword}, withCookie(c))
	ro := decodeBody[tokenDTO](t, w)
	expectError(t, f.do("POST", "/api/login-keys/exchange", body, bearer(ro.Token), noMintyx()), http.StatusForbidden, codeForbidden, "")

	tok := f.writeToken(c, "Myntra", true)
	bad := k.input("Mac", "write")
	bad["publicKey"] = base64.StdEncoding.EncodeToString([]byte("short"))
	expectError(t, f.do("POST", "/api/login-keys/exchange", map[string]any{"keys": []any{bad}}, bearer(tok.Token), noMintyx()),
		http.StatusBadRequest, codeInvalid, "publicKey")
	// A refused exchange leaves the token working.
	expectStatus(t, f.do("GET", "/api/lines", nil, bearer(tok.Token)), http.StatusOK)
}

func TestOnlyPairingTokensAreExchanged(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exchange := func(tok string) *httptest.ResponseRecorder {
		body := map[string]any{"keys": []any{newEd25519LoginKey(t).input("Mac", "write")}}
		return f.do("POST", "/api/login-keys/exchange", body, bearer(tok), noMintyx())
	}
	script := f.writeToken(c, "backup script", false)
	// What `mintyx token create` makes, for the deployer to pair Myntra with.
	_, cli, err := CreateAPIToken(t.Context(), f.st, "Myntra", model.TokenWrite)
	if err != nil {
		t.Fatal(err)
	}
	ts := decodeBody[[]tokenDTO](t, f.do("GET", "/api/tokens", nil, withCookie(c)))
	if len(ts) != 2 || ts[0].Pairing || !ts[1].Pairing {
		t.Fatalf("tokens = %+v", ts)
	}

	expectError(t, exchange(script.Token), http.StatusForbidden, codeForbidden, "pairing")
	expectStatus(t, f.do("GET", "/api/lines", nil, bearer(script.Token)), http.StatusOK)
	expectStatus(t, exchange(cli), http.StatusCreated)
	expectStatus(t, exchange(f.writeToken(c, "Myntra on the phone", true).Token), http.StatusCreated)
}

// Myntra releases from before pairing tokens, and settings pages loaded before the upgrade,
// leave "pairing" out. The read-write tokens they name as Myntra does are pairing tokens, as the
// upgrade made the ones before, so the devices they pair can move to keys.
func TestMyntraTokensPairWhenPairingIsLeftOut(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	for _, tc := range []struct {
		body    map[string]any
		pairing bool
	}{
		{map[string]any{"name": "Myntra", "scope": "write"}, true},
		{map[string]any{"name": " Myntra 2 ", "scope": "write"}, true},
		{map[string]any{"name": "Myntra 10", "scope": "write"}, true},
		{map[string]any{"name": "Myntra 3", "scope": "read"}, false},
		{map[string]any{"name": "Myntra 1", "scope": "write"}, false},
		{map[string]any{"name": "Myntra 04", "scope": "write"}, false},
		{map[string]any{"name": "Myntra x", "scope": "write"}, false},
		{map[string]any{"name": "Myntra 5x", "scope": "write"}, false},
		{map[string]any{"name": "Myntrax", "scope": "write"}, false},
		{map[string]any{"name": "myntra 6", "scope": "write"}, false},
		// Saying so wins over the name.
		{map[string]any{"name": "Myntra 7", "scope": "write", "pairing": false}, false},
		{map[string]any{"name": "backup", "scope": "write", "pairing": true}, true},
	} {
		tc.body["password"] = testPassword
		w := f.do("POST", "/api/tokens", tc.body, withCookie(c))
		expectStatus(t, w, http.StatusCreated)
		if got := decodeBody[tokenDTO](t, w); got.Pairing != tc.pairing {
			t.Errorf("%v made pairing = %v, want %v", tc.body, got.Pairing, tc.pairing)
		}
	}
	// What a released Myntra's "connect another device" sends has no password, and is refused
	// without counting against anyone. With the password the token pairs the new device.
	expectError(t, f.do("POST", "/api/tokens", map[string]any{"name": "Myntra 8", "scope": "write"}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "password")
	w := f.do("POST", "/api/tokens", map[string]any{"name": "Myntra 8", "scope": "write", "password": testPassword}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	keys := map[string]any{"keys": []any{newEd25519LoginKey(t).input("Mac", "read")}}
	expectStatus(t, f.do("POST", "/api/login-keys/exchange", keys, bearer(decodeBody[tokenDTO](t, w).Token), noMintyx()),
		http.StatusCreated)
}

func TestLoginKeyScopes(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	soft, hard := newEd25519LoginKey(t), newP256LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", soft.input("Mac", "read"), withCookie(c)), http.StatusCreated)
	expectStatus(t, f.do("POST", "/api/login-keys", hard.input("Mac hardware", "write"), withCookie(c)), http.StatusCreated)

	ro := f.loginWithKey(soft)
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(ro)), http.StatusOK)
	expectStatus(t, f.do("GET", "/api/login-keys", nil, withCookie(ro)), http.StatusOK)
	expectError(t, f.do("POST", "/api/lines", realityLine("r", 443), withCookie(ro)), http.StatusForbidden, codeForbidden, "scope")
	expectError(t, f.do("POST", "/api/tokens", map[string]string{"name": "x", "scope": "write", "password": testPassword}, withCookie(ro)),
		http.StatusForbidden, codeForbidden, "scope")

	rw := f.loginWithKey(hard)
	expectStatus(t, f.do("POST", "/api/lines", realityLine("r", 443), withCookie(rw)), http.StatusCreated)

	// A hardware key's session lasts minutes; the everyday key's lasts a day.
	*f.clock = f.clock.Add(hardwareSessionTTL + time.Second)
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(rw)), http.StatusUnauthorized, codeUnauthorized, "")
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(ro)), http.StatusOK)
}

func (f *fixture) signInWithKey(k testLoginKey, pub, ch string) *httptest.ResponseRecorder {
	f.t.Helper()
	return f.do("POST", "/api/login/key", map[string]string{"publicKey": pub, "challenge": ch, "signature": k.sign(f.t, ch)})
}

func TestLoginKeyChallengeSignsInOnce(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k, other := newEd25519LoginKey(t), newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)

	ch := f.keyChallenge()
	expectError(t, f.signInWithKey(other, k.pub, ch), http.StatusUnauthorized, codeUnauthorized, "")
	expectStatus(t, f.signInWithKey(k, k.pub, ch), http.StatusOK)
	expectError(t, f.signInWithKey(k, k.pub, ch), http.StatusUnauthorized, codeUnauthorized, "challenge")

	// A hardware key may take a while to ask its owner.
	ch = f.keyChallenge()
	*f.clock = f.clock.Add(keyChallengeTTL - time.Second)
	expectStatus(t, f.signInWithKey(k, k.pub, ch), http.StatusOK)
	ch = f.keyChallenge()
	*f.clock = f.clock.Add(keyChallengeTTL)
	expectError(t, f.signInWithKey(k, k.pub, ch), http.StatusUnauthorized, codeUnauthorized, "challenge")

	// A key nobody added signs in to nothing, however good its signature.
	ch = f.keyChallenge()
	expectError(t, f.signInWithKey(other, other.pub, ch), http.StatusUnauthorized, codeUnauthorized, "")
}

func TestForgedLoginKeyChallengesAreRefused(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	later, err := base64.RawURLEncoding.DecodeString(f.keyChallenge())
	if err != nil {
		t.Fatal(err)
	}
	later[0]++
	forged := []string{"", "not a challenge", base64.RawURLEncoding.EncodeToString(later), newFixture(t, nil).keyChallenge()}
	// Refusing them counts against nobody.
	for range loginMaxFailures {
		for _, ch := range forged {
			expectError(t, f.signInWithKey(k, k.pub, ch), http.StatusUnauthorized, codeUnauthorized, "challenge")
		}
	}
	f.loginWithKey(k)
}

func TestAskingForChallengesKeepsNobodyOut(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	for range 1000 {
		expectStatus(t, f.do("POST", "/api/login/key/challenge", nil, fromAddr("203.0.113.9:40000")), http.StatusOK)
	}
	f.loginWithKey(k)
}

// Failed key sign-ins are throttled: past loginMaxFailures they get 429 and are not logged. The
// challenge stays open, and a key that signs right still gets in.
func TestLoginKeyFailuresAreRateLimited(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	forged := map[string]string{"publicKey": k.pub, "signature": "AAAA"}
	for i := range loginMaxFailures + 1 {
		forged["challenge"] = f.keyChallenge()
		w := f.do("POST", "/api/login/key", forged)
		if i < loginMaxFailures {
			expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
		} else {
			expectError(t, w, http.StatusTooManyRequests, codeRateLimited, "")
		}
	}
	if n := f.timesLogged("login.fail"); n != loginMaxFailures {
		t.Errorf("%d failed key sign-ins logged, want %d", n, loginMaxFailures)
	}
	expectStatus(t, f.do("POST", "/api/login/key/challenge", nil), http.StatusOK)
	f.loginWithKey(k)
}

// A key keeps only its newest sessions, so a stolen key cannot fill the panel's memory with them.
func TestALoginKeyKeepsItsNewestSessions(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k, other := newEd25519LoginKey(t), newEd25519LoginKey(t)
	id := decodeBody[loginKeyDTO](t, f.do("POST", "/api/login-keys", k.input("stolen", "read"), withCookie(c))).ID
	expectStatus(t, f.do("POST", "/api/login-keys", other.input("Mac", "read"), withCookie(c)), http.StatusCreated)
	others := f.loginWithKey(other)

	var cookies []*http.Cookie
	for range 20 {
		// Slow enough to stay under the limit on sign-ins.
		*f.clock = f.clock.Add(time.Minute)
		cookies = append(cookies, f.loginWithKey(k))
	}
	f.srv.authMu.Lock()
	n := 0
	for _, se := range f.srv.sessions {
		if se.keyID == id {
			n++
		}
	}
	total := len(f.srv.sessions)
	f.srv.authMu.Unlock()
	if n != maxKeySessions || total != maxKeySessions+2 {
		t.Fatalf("%d sessions of the key, %d in all; want %d and %d", n, total, maxKeySessions, maxKeySessions+2)
	}
	for i, ck := range cookies {
		w := f.do("GET", "/api/lines", nil, withCookie(ck))
		if kept := i >= len(cookies)-maxKeySessions; kept {
			expectStatus(t, w, http.StatusOK)
		} else {
			expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
		}
	}
	// Another key's session and the password's are not the key's to end.
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(others)), http.StatusOK)
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(c)), http.StatusOK)
}

func (f *fixture) loginOKs() int {
	f.t.Helper()
	entries, err := f.st.ListAudit(f.t.Context(), 1000, 0)
	if err != nil {
		f.t.Fatal(err)
	}
	n := 0
	for _, e := range entries {
		if e.Action == "login.ok" {
			n += e.Count
		}
	}
	return n
}

// A stolen key signing in over and over is turned away after maxKeySignIns in keySignInWindow,
// so what its sign-ins leave behind, used challenges and login.ok entries, stays bounded.
func TestLoginKeySignInsAreRateLimited(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k, other := newEd25519LoginKey(t), newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("stolen", "read"), withCookie(c)), http.StatusCreated)
	expectStatus(t, f.do("POST", "/api/login-keys", other.input("Mac", "read"), withCookie(c)), http.StatusCreated)
	start := f.clock.Add(0)
	for range maxKeySignIns {
		f.loginWithKey(k)
		*f.clock = f.clock.Add(time.Second)
	}
	for range 50 {
		w := f.signInWithKey(k, k.pub, f.keyChallenge())
		expectError(t, w, http.StatusTooManyRequests, codeRateLimited, "")
		if got, want := w.Header().Get("Retry-After"), strconv.Itoa(int(start.Add(keySignInWindow).Sub(*f.clock).Seconds())+1); got != want {
			t.Fatalf("Retry-After = %q, want %q", got, want)
		}
	}
	f.srv.authMu.Lock()
	used := len(f.srv.usedKeyChallenges)
	f.srv.authMu.Unlock()
	if used != maxKeySignIns || f.loginOKs() != maxKeySignIns {
		t.Fatalf("%d used challenges, %d login.ok entries; want %d of each", used, f.loginOKs(), maxKeySignIns)
	}
	// Turning the key away counts against nobody: the address, another key and the password
	// still sign in.
	f.loginWithKey(other)
	expectStatus(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}), http.StatusNoContent)

	// A challenge turned away still signs in once the key's first sign-in has left the window.
	ch := f.keyChallenge()
	expectError(t, f.signInWithKey(k, k.pub, ch), http.StatusTooManyRequests, codeRateLimited, "")
	*f.clock = start.Add(keySignInWindow)
	expectStatus(t, f.signInWithKey(k, k.pub, ch), http.StatusOK)
	expectError(t, f.signInWithKey(k, k.pub, f.keyChallenge()), http.StatusTooManyRequests, codeRateLimited, "")
}

func TestRevokingOrNarrowingALoginKeyEndsItsSessions(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	w := f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c))
	id := decodeBody[loginKeyDTO](t, w).ID
	path := "/api/login-keys/" + itoa(id)

	s := f.loginWithKey(k)
	w = f.do("PUT", path, map[string]string{"scope": "read"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusUnauthorized, codeUnauthorized, "")
	s = f.loginWithKey(k)
	expectError(t, f.do("POST", "/api/lines", realityLine("r", 443), withCookie(s)), http.StatusForbidden, codeForbidden, "scope")

	expectStatus(t, f.do("DELETE", path, nil, withCookie(c)), http.StatusNoContent)
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusUnauthorized, codeUnauthorized, "")
	// The password's own session is not the key's and stays.
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(c)), http.StatusOK)
}

// A sign-in racing the change, or `mintyx reset-password` in another process, changes the key
// without ending its sessions here; the stored key still decides.
func TestLoginKeySessionsFollowTheStoredKey(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	id := decodeBody[loginKeyDTO](t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c))).ID
	s := f.loginWithKey(k)

	if err := f.st.SetLoginKeyScope(t.Context(), id, model.TokenRead); err != nil {
		t.Fatal(err)
	}
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusOK)
	expectError(t, f.do("POST", "/api/lines", realityLine("r", 443), withCookie(s)), http.StatusForbidden, codeForbidden, "scope")

	if err := f.st.DeleteLoginKey(t.Context(), id); err != nil {
		t.Fatal(err)
	}
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusUnauthorized, codeUnauthorized, "")
	if got := strings.TrimSpace(f.do("GET", "/api/session", nil, withCookie(s)).Body.String()); got != `{"needsSetup":false,"username":null}` {
		t.Fatalf("session after the key went = %s", got)
	}
	f.srv.authMu.Lock()
	n := len(f.srv.sessions)
	f.srv.authMu.Unlock()
	if n != 1 {
		t.Fatalf("%d sessions left, want only the password's", n)
	}
}

func TestLoginKeySessionsEndWithThePassword(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	s := f.loginWithKey(k)
	if _, _, err := ResetAdminPassword(t.Context(), f.st); err != nil {
		t.Fatal(err)
	}
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusUnauthorized, codeUnauthorized, "")

	if _, _, n, err := ResetAdminPasswordRemovingLoginKeys(t.Context(), f.st); err != nil || n != 1 {
		t.Fatalf("ResetAdminPasswordRemovingLoginKeys removed %d, %v", n, err)
	}
	ch := f.keyChallenge()
	w := f.do("POST", "/api/login/key", map[string]string{"publicKey": k.pub, "challenge": ch, "signature": k.sign(t, ch)})
	expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
}

func TestLoginKeyRejectsDuplicatesAndBadInput(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	expectError(t, f.do("POST", "/api/login-keys", k.input("Other", "write"), withCookie(c)), http.StatusConflict, codeConflict, "publicKey")

	in := newP256LoginKey(t).input("Mac", "write")
	in["algorithm"] = "ed25519"
	expectError(t, f.do("POST", "/api/login-keys", in, withCookie(c)), http.StatusBadRequest, codeInvalid, "publicKey")
	in = newEd25519LoginKey(t).input("Mac", "admin")
	expectError(t, f.do("POST", "/api/login-keys", in, withCookie(c)), http.StatusBadRequest, codeInvalid, "scope")
	in = newEd25519LoginKey(t).input("", "read")
	expectError(t, f.do("POST", "/api/login-keys", in, withCookie(c)), http.StatusBadRequest, codeInvalid, "name")
}

func TestKeySignInLeavesPasswordFailuresCounted(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "read"), withCookie(c)), http.StatusCreated)
	wrong := map[string]string{"username": testUser, "password": "not the password"}
	for range loginMaxFailures - 1 {
		expectError(t, f.do("POST", "/api/login", wrong), http.StatusUnauthorized, codeUnauthorized, "")
	}
	f.loginWithKey(k)
	expectError(t, f.do("POST", "/api/login", wrong), http.StatusUnauthorized, codeUnauthorized, "")
	expectError(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}),
		http.StatusTooManyRequests, codeRateLimited, "")
}

func TestPasswordChangeEndsTheKeySessionThatMadeIt(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	expectStatus(t, f.do("POST", "/api/login-keys", k.input("Mac", "write"), withCookie(c)), http.StatusCreated)
	s := f.loginWithKey(k)
	const changed = "a brand new password"
	expectStatus(t, f.do("PUT", "/api/password", map[string]string{"current": testPassword, "new": changed}, withCookie(s)),
		http.StatusNoContent)
	expectError(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusUnauthorized, codeUnauthorized, "")

	// A password session that changes the password keeps going, as before.
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": changed})
	expectStatus(t, w, http.StatusNoContent)
	pw := sessionCookieOf(t, w)
	expectStatus(t, f.do("PUT", "/api/password", map[string]string{"current": changed, "new": testPassword}, withCookie(pw)),
		http.StatusNoContent)
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(pw)), http.StatusOK)

	// Turning two-step sign-in on keeps the session that did it, a key's too.
	s = f.loginWithKey(k)
	f.enableTOTP(s)
	expectStatus(t, f.do("GET", "/api/lines", nil, withCookie(s)), http.StatusOK)
}
