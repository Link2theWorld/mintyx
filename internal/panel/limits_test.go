package panel

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"sync"
	"testing"
	"time"
)

var (
	wrongLogin = map[string]string{"username": testUser, "password": "not the password"}
	rightLogin = map[string]string{"username": testUser, "password": testPassword}
)

// addLoginKey adds k from session c.
func (f *fixture) addLoginKey(c *http.Cookie, k testLoginKey, name, scope string) loginKeyDTO {
	f.t.Helper()
	w := f.do("POST", "/api/login-keys", k.input(name, scope), withCookie(c))
	expectStatus(f.t, w, http.StatusCreated)
	return decodeBody[loginKeyDTO](f.t, w)
}

// timesLogged is how many times action was logged.
func (f *fixture) timesLogged(action string) int {
	f.t.Helper()
	entries, err := f.st.ListAudit(f.t.Context(), 100000, 0)
	if err != nil {
		f.t.Fatal(err)
	}
	n := 0
	for _, e := range entries {
		if e.Action == action {
			n += e.Count
		}
	}
	return n
}

// loggedTargets are the targets of the entries logged with action.
func (f *fixture) loggedTargets(action string) []string {
	f.t.Helper()
	entries, err := f.st.ListAudit(f.t.Context(), 100000, 0)
	if err != nil {
		f.t.Fatal(err)
	}
	var out []string
	for _, e := range entries {
		if e.Action == action {
			out = append(out, e.Target)
		}
	}
	return out
}

// deviceCookieOf is the cookie a browser that signed in with the password is known by.
func deviceCookieOf(t *testing.T, w *httptest.ResponseRecorder) *http.Cookie {
	t.Helper()
	for _, c := range w.Result().Cookies() {
		if c.Name == "mintyx_device" && c.Value != "" {
			return c
		}
	}
	t.Fatalf("no device cookie in the answer (status %d, body %s)", w.Code, w.Body)
	return nil
}

// Whoever has an IPv6 address has the /64 around it: its addresses share one count. An IPv4
// address written the IPv6 way is the IPv4 address.
func TestWrongPasswordsCountAnIPv6SubnetAsOneSource(t *testing.T) {
	f := newFixture(t, nil)
	f.setup()
	for i := range loginMaxFailures {
		w := f.do("POST", "/api/login", wrongLogin, fromAddr(fmt.Sprintf("[2001:db8:1:2::%x]:443", i+1)))
		expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, fromAddr("[2001:db8:1:2:ffff:ffff:ffff:fff0]:443")),
		http.StatusTooManyRequests, codeRateLimited, "")
	// The next /64 is somebody else's.
	expectStatus(t, f.do("POST", "/api/login", rightLogin, fromAddr("[2001:db8:1:3::1]:443")), http.StatusNoContent)

	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/login", wrongLogin, fromAddr("192.0.2.7:1")), http.StatusUnauthorized, codeUnauthorized, "")
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, fromAddr("[::ffff:192.0.2.7]:2")), http.StatusTooManyRequests, codeRateLimited, "")
	expectStatus(t, f.do("POST", "/api/login", rightLogin, fromAddr("192.0.2.8:1")), http.StatusNoContent)
}

// A flood of failed key sign-ins, from more addresses than any table holds, each its own /64,
// keeps nobody out: the admin's password still signs in from an address never seen before, a
// key from the flood's own addresses does too, and challenges are handed out as before.
func TestFailedKeySignInsFromEverywhereKeepNobodyOut(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	f.addLoginKey(c, k, "Mac", "write")

	stranger := newEd25519LoginKey(t)
	ch := f.keyChallenge()
	forged := map[string]string{"publicKey": stranger.pub, "challenge": ch, "signature": stranger.sign(t, ch)}
	for i := range 4100 {
		w := f.do("POST", "/api/login/key", forged, fromAddr(fmt.Sprintf("[2001:db8:%x::1]:443", i)))
		if w.Code != http.StatusUnauthorized && w.Code != http.StatusTooManyRequests {
			t.Fatalf("key sign-in %d: %d %s", i, w.Code, w.Body)
		}
	}
	newcomer := fromAddr("198.51.100.99:1")
	expectStatus(t, f.do("POST", "/api/login/key/challenge", nil, newcomer), http.StatusOK)
	expectStatus(t, f.do("POST", "/api/login", rightLogin, newcomer), http.StatusNoContent)
	ch = f.keyChallenge()
	w := f.do("POST", "/api/login/key", map[string]string{"publicKey": k.pub, "challenge": ch, "signature": k.sign(t, ch)},
		fromAddr("[2001:db8:1::1]:443"))
	expectStatus(t, w, http.StatusOK)
}

// Wrong passwords keep no key out, and failed key sign-ins keep no password out: Myntra still
// signs in with its key from the address someone guesses passwords from. Failed key sign-ins
// are limited on their own: past the first few from one address they get 429 and are not
// logged, while a key that signs right still gets in.
func TestKeySignInsAndPasswordsAreLimitedApart(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	f.addLoginKey(c, k, "Mac", "write")

	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/login", wrongLogin), http.StatusUnauthorized, codeUnauthorized, "")
	}
	expectError(t, f.do("POST", "/api/login", rightLogin), http.StatusTooManyRequests, codeRateLimited, "")
	f.loginWithKey(k)

	other := fromAddr("203.0.113.9:1")
	stranger := newEd25519LoginKey(t)
	before := f.timesLogged("login.fail")
	for i := range 3 * loginMaxFailures {
		ch := f.keyChallenge()
		w := f.do("POST", "/api/login/key", map[string]string{"publicKey": stranger.pub, "challenge": ch, "signature": stranger.sign(t, ch)}, other)
		if i < loginMaxFailures {
			expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
		} else {
			expectError(t, w, http.StatusTooManyRequests, codeRateLimited, "")
		}
	}
	if n := f.timesLogged("login.fail") - before; n != loginMaxFailures {
		t.Fatalf("%d failed key sign-ins logged, want %d", n, loginMaxFailures)
	}
	expectStatus(t, f.do("POST", "/api/login/key/challenge", nil, other), http.StatusOK)
	ch := f.keyChallenge()
	expectStatus(t, f.do("POST", "/api/login/key", map[string]string{"publicKey": k.pub, "challenge": ch, "signature": k.sign(t, ch)}, other),
		http.StatusOK)
	expectStatus(t, f.do("POST", "/api/login", rightLogin, other), http.StatusNoContent)
}

// A wrong password counts from the moment it is being checked, so sending many at once gets no
// more of them checked than sending them one by one.
func TestWrongPasswordsSentAtOnceCountAsTheyStart(t *testing.T) {
	f := newFixture(t, nil)
	f.setup()
	const n = 40
	codes := make([]int, n)
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range n {
		wg.Go(func() {
			<-start
			codes[i] = f.do("POST", "/api/login", wrongLogin).Code
		})
	}
	close(start)
	wg.Wait()
	checked := 0
	for _, code := range codes {
		switch code {
		case http.StatusUnauthorized:
			checked++
		case http.StatusTooManyRequests:
		default:
			t.Fatalf("status %d", code)
		}
	}
	if checked > loginMaxFailures {
		t.Fatalf("%d wrong passwords sent at once were checked, want at most %d", checked, loginMaxFailures)
	}
}

// A browser that has signed in with the password is known by its device cookie, and counted on
// its own: guesses sent from its address, as everybody's are in the deployer's tunnel, keep it
// no longer out. Its own failures still count, against it alone.
func TestABrowserThatSignedInBeforeIsCountedOnItsOwn(t *testing.T) {
	f := newFixture(t, nil)
	f.setup()
	tunnel := fromAddr("127.0.0.1:50000")
	w := f.do("POST", "/api/login", rightLogin, tunnel)
	expectStatus(t, w, http.StatusNoContent)
	device := deviceCookieOf(t, w)
	if !device.HttpOnly || device.SameSite != http.SameSiteStrictMode || device.MaxAge <= 0 {
		t.Fatalf("device cookie = %+v", device)
	}

	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/login", wrongLogin, tunnel), http.StatusUnauthorized, codeUnauthorized, "")
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, tunnel), http.StatusTooManyRequests, codeRateLimited, "")
	expectStatus(t, f.do("POST", "/api/login", rightLogin, tunnel, withCookie(device)), http.StatusNoContent)
	// Signing in with the device clears the device's count, not the address's.
	expectError(t, f.do("POST", "/api/login", rightLogin, tunnel), http.StatusTooManyRequests, codeRateLimited, "")

	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/login", wrongLogin, tunnel, withCookie(device)), http.StatusUnauthorized, codeUnauthorized, "")
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, tunnel, withCookie(device)), http.StatusTooManyRequests, codeRateLimited, "")
	// A cookie the panel did not make is no cookie: the address's count applies.
	tail := "AAAA"
	if strings.HasSuffix(device.Value, tail) {
		tail = "BBBB"
	}
	forged := &http.Cookie{Name: device.Name, Value: device.Value[:len(device.Value)-len(tail)] + tail}
	expectStatus(t, f.do("POST", "/api/login", rightLogin, fromAddr("192.0.2.9:1"), withCookie(forged)), http.StatusNoContent)
}

// Addresses the panel does not know share one count of wrong passwords between them, so a new
// address for every guess gains nothing; a browser that signed in before is not held to it.
func TestWrongPasswordsFromManyAddressesShareOneCount(t *testing.T) {
	f := newFixture(t, nil)
	f.setup()
	signedIn := f.do("POST", "/api/login", rightLogin, fromAddr("192.0.2.1:1"))
	expectStatus(t, signedIn, http.StatusNoContent)
	guesses := 0
	for ; ; guesses++ {
		w := f.do("POST", "/api/login", wrongLogin, fromAddr(fmt.Sprintf("[2001:db8:%x::1]:443", guesses)))
		if w.Code == http.StatusTooManyRequests {
			break
		}
		expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
		if guesses >= 200 {
			t.Fatalf("%d addresses each guessed once and none was turned away", guesses)
		}
	}
	device := deviceCookieOf(t, signedIn)
	newcomer := fromAddr("203.0.113.50:1")
	expectError(t, f.do("POST", "/api/login", rightLogin, newcomer), http.StatusTooManyRequests, codeRateLimited, "")
	expectStatus(t, f.do("POST", "/api/login", rightLogin, newcomer, withCookie(device)), http.StatusNoContent)
	// The count goes down as the guesses age.
	*f.clock = f.clock.Add(loginLockout + time.Second)
	expectStatus(t, f.do("POST", "/api/login", rightLogin, newcomer), http.StatusNoContent)
}

// X-Forwarded-For is the proxy's to set. A client that reaches the panel some other way is
// counted, and logged, by the address it comes from, whatever the header says.
func TestForwardedForCountsOnlyFromTheProxy(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.TrustProxy = true })
	f.setup()
	direct := fromAddr("203.0.113.5:40000")
	for i := range loginMaxFailures {
		w := f.do("POST", "/api/login", wrongLogin, direct, withHeader("X-Forwarded-For", fmt.Sprintf("192.0.2.%d", i+1)))
		expectError(t, w, http.StatusUnauthorized, codeUnauthorized, "")
	}
	if a := f.lastAudit(); a.Action != "login.fail" || a.RemoteIP != "203.0.113.5" {
		t.Fatalf("audit = %+v, want login.fail from 203.0.113.5", a)
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, direct, withHeader("X-Forwarded-For", "192.0.2.200")),
		http.StatusTooManyRequests, codeRateLimited, "")

	// The proxy on this host, which the panel trusts by default, names the client.
	proxy := fromAddr("127.0.0.1:50000")
	w := f.do("POST", "/api/login", rightLogin, proxy, withHeader("X-Forwarded-For", "198.51.100.30"))
	expectStatus(t, w, http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "login.ok" || a.RemoteIP != "198.51.100.30" {
		t.Fatalf("audit = %+v, want login.ok from 198.51.100.30", a)
	}
	// Anybody else on this host can claim to be that client too, and lock its address out, but
	// not the browser it signed in with.
	device := deviceCookieOf(t, w)
	for range loginMaxFailures {
		f.do("POST", "/api/login", wrongLogin, proxy, withHeader("X-Forwarded-For", "198.51.100.30"))
	}
	expectError(t, f.do("POST", "/api/login", rightLogin, proxy, withHeader("X-Forwarded-For", "198.51.100.30")),
		http.StatusTooManyRequests, codeRateLimited, "")
	expectStatus(t, f.do("POST", "/api/login", rightLogin, proxy, withHeader("X-Forwarded-For", "198.51.100.30"), withCookie(device)),
		http.StatusNoContent)
}

// The proxies the panel trusts can be named.
func TestForwardedForFromNamedProxies(t *testing.T) {
	f := newFixture(t, func(c *Config) {
		c.TrustProxy = true
		c.TrustedProxies = []netip.Prefix{netip.MustParsePrefix("10.0.0.0/8"), netip.MustParsePrefix("192.0.2.10/32")}
	})
	f.setup()
	for _, tc := range []struct{ peer, want string }{
		{"10.1.2.3:40000", "198.51.100.30"},
		{"192.0.2.10:40000", "198.51.100.30"},
		{"192.0.2.11:40000", "192.0.2.11"},
		{"127.0.0.1:40000", "127.0.0.1"},
	} {
		f.do("POST", "/api/login", wrongLogin, fromAddr(tc.peer), withHeader("X-Forwarded-For", "198.51.100.30"))
		if a := f.lastAudit(); a.RemoteIP != tc.want {
			t.Errorf("from %s: audit remote IP %q, want %q", tc.peer, a.RemoteIP, tc.want)
		}
	}
}

// A token refused over and over is logged a few times, not once for every call: the call is
// named by its route, repeats in a row merge, and past a budget nothing more is logged until
// the budget's window has passed.
func TestRefusedTokenCallsAreLoggedWithinABudget(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/tokens", map[string]any{"name": "reader", "scope": "read", "password": testPassword}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	tok := decodeBody[tokenDTO](t, w).Token
	refuse := func(method, path string) {
		t.Helper()
		expectError(t, f.do(method, path, map[string]any{"name": "x"}, bearer(tok)), http.StatusForbidden, codeForbidden, "")
	}
	for i := range 100 {
		refuse([]string{"PUT", "DELETE"}[i%2], fmt.Sprintf("/api/clients/%d", i))
	}
	entries, err := f.st.ListAudit(t.Context(), 1000, 0)
	if err != nil {
		t.Fatal(err)
	}
	n := 0
	for _, e := range entries {
		if e.Action != "token.refused" {
			continue
		}
		n++
		if e.Target != "PUT /api/clients/{id}" && e.Target != "DELETE /api/clients/{id}" {
			t.Errorf("refused call logged as %q, want its route", e.Target)
		}
	}
	if n == 0 || n > refusedLogBudget {
		t.Fatalf("%d entries logged for 100 refused calls, want 1 to %d", n, refusedLogBudget)
	}

	*f.clock = f.clock.Add(refusedLogWindow + time.Second)
	for i := range 4 {
		refuse("PUT", fmt.Sprintf("/api/clients/%d", i))
	}
	got := decodeBody[struct {
		Entries []struct {
			Action string
			Target string
			Count  int
			At     time.Time
			LastAt time.Time
		}
	}](t, f.do("GET", "/api/audit?limit=1", nil, withCookie(c)))
	if len(got.Entries) != 1 {
		t.Fatalf("audit = %+v", got)
	}
	if e := got.Entries[0]; e.Action != "token.refused" || e.Count != 4 || e.LastAt.Before(e.At) {
		t.Errorf("newest entry = %+v; want token.refused 4 times", e)
	}
}

// Making a lasting credential takes the password, so a session left open, or one a lost
// device's key opened, cannot make one of its own. A missing password is never counted, as
// clients from before send none; a wrong one counts like a failed sign-in.
func TestNewCredentialsTakeThePassword(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	lost := newEd25519LoginKey(t)
	f.addLoginKey(c, lost, "lost phone", "write")
	s := f.loginWithKey(lost)
	other := newEd25519LoginKey(t)
	token := func(password string) map[string]any {
		return map[string]any{"name": "mine", "scope": "write", "password": password}
	}
	key := func(password string) map[string]any {
		in := other.input("mine", "write")
		in["password"] = password
		return in
	}
	for _, tc := range []struct {
		path string
		body func(string) map[string]any
	}{{"/api/tokens", token}, {"/api/login-keys", key}} {
		for range loginMaxFailures + 1 {
			expectError(t, f.do("POST", tc.path, tc.body(""), withCookie(s)), http.StatusBadRequest, codeInvalid, "password")
		}
		expectError(t, f.do("POST", tc.path, tc.body("not the password"), withCookie(s)), http.StatusBadRequest, codeInvalid, "password")
	}
	for range loginMaxFailures - 2 {
		expectError(t, f.do("POST", "/api/tokens", token("not the password"), withCookie(s)), http.StatusBadRequest, codeInvalid, "password")
	}
	expectError(t, f.do("POST", "/api/tokens", token(testPassword), withCookie(s)), http.StatusTooManyRequests, codeRateLimited, "")
	if n := len(f.loggedTargets("token.create")) + len(f.loggedTargets("loginkey.add")); n != 1 {
		t.Fatalf("%d credentials made, want only the lost phone's key", n)
	}

	elsewhere := fromAddr("192.0.2.200:1")
	expectStatus(t, f.do("POST", "/api/tokens", token(testPassword), withCookie(s), elsewhere), http.StatusCreated)
	expectStatus(t, f.do("POST", "/api/login-keys", key(testPassword), withCookie(s), elsewhere), http.StatusCreated)
}

// What a login key's session does is logged as the key's, so the changes a lost device's key
// makes stand out from the admin's own.
func TestKeySessionActionsNameTheKey(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	k := newEd25519LoginKey(t)
	f.addLoginKey(c, k, "lost phone", "write")
	s := f.loginWithKey(k)
	logged := func(action, actor string) {
		t.Helper()
		if a := f.lastAudit(); a.Action != action || a.Actor != actor {
			t.Errorf("logged %s by %q, want %s by %q", a.Action, a.Actor, action, actor)
		}
	}
	logged("login.ok", "key:lost phone")
	expectStatus(t, f.do("POST", "/api/clients", map[string]any{"name": "phone", "quotaBytes": 0}, withCookie(s)), http.StatusCreated)
	logged("client.create", "key:lost phone")
	expectStatus(t, f.do("POST", "/api/tokens", map[string]any{"name": "mine", "scope": "write", "password": testPassword}, withCookie(s)),
		http.StatusCreated)
	logged("token.create", "key:lost phone")
	expectStatus(t, f.do("POST", "/api/logout", nil, withCookie(s)), http.StatusNoContent)
	logged("logout", "key:lost phone")

	expectStatus(t, f.do("POST", "/api/clients", map[string]any{"name": "laptop", "quotaBytes": 0}, withCookie(c)), http.StatusCreated)
	logged("client.create", "")
}
