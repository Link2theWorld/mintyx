package panel

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/totp"
)

// The panel serving HTTPS itself: the session cookie is Secure and a page served over https
// passes the same-origin check, while the same host over plain http does not.
func TestHTTPSLoginPassesSameOriginCheck(t *testing.T) {
	f := newFixture(t, nil)
	ts := httptest.NewUnstartedServer(f.srv)
	ts.StartTLS()
	defer ts.Close()
	client := ts.Client()
	client.Jar, _ = cookiejar.New(nil)
	creds := map[string]string{"username": testUser, "password": testPassword}
	post := func(path string, body any, origin string) *http.Response {
		t.Helper()
		raw, _ := json.Marshal(body)
		req, _ := http.NewRequestWithContext(t.Context(), "POST", ts.URL+path, bytes.NewReader(raw))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Mintyx", "1")
		req.Header.Set("Origin", origin)
		resp, err := client.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		return resp
	}

	if resp := post("/api/setup", f.setupBody(testUser, testPassword), ts.URL); resp.StatusCode != http.StatusNoContent {
		t.Fatalf("setup over https: %d", resp.StatusCode)
	}
	if resp := post("/api/logout", nil, ts.URL); resp.StatusCode != http.StatusNoContent {
		t.Fatalf("logout: %d", resp.StatusCode)
	}
	resp := post("/api/login", creds, ts.URL)
	if resp.StatusCode != http.StatusNoContent {
		t.Fatalf("login over https: %d", resp.StatusCode)
	}
	var secure bool
	for _, c := range resp.Cookies() {
		secure = secure || (c.Name == sessionCookie && c.Secure)
	}
	if !secure {
		t.Fatal("the session cookie set over https is not Secure")
	}
	plain := "http://" + strings.TrimPrefix(ts.URL, "https://")
	if resp := post("/api/clients", map[string]string{"name": "phone"}, plain); resp.StatusCode != http.StatusForbidden {
		t.Fatalf("an http origin against the https panel: %d, want 403", resp.StatusCode)
	}
	if resp := post("/api/clients", map[string]string{"name": "phone"}, ts.URL); resp.StatusCode != http.StatusCreated {
		t.Fatalf("create over https: %d", resp.StatusCode)
	}
}

type totpSetupResp struct {
	Secret string `json:"secret"`
	URI    string `json:"uri"`
}

type loginResp struct {
	TOTPRequired bool   `json:"totpRequired"`
	Challenge    string `json:"challenge"`
}

func (f *fixture) code(secret string) string {
	f.t.Helper()
	c, err := totp.Code(secret, totp.Step(*f.clock))
	if err != nil {
		f.t.Fatal(err)
	}
	return c
}

// enableTOTP turns two-step sign-in on from session c and returns the key.
func (f *fixture) enableTOTP(c *http.Cookie) string {
	f.t.Helper()
	setup := decodeBody[totpSetupResp](f.t, f.do("POST", "/api/totp/setup", nil, withCookie(c)))
	expectStatus(f.t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": f.code(setup.Secret)}, withCookie(c)), http.StatusNoContent)
	// The code that confirmed the key is spent; sign-ins in the tests use the next step's.
	*f.clock = f.clock.Add(totp.Period)
	return setup.Secret
}

func (f *fixture) passwordStep() loginResp {
	f.t.Helper()
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword})
	expectStatus(f.t, w, http.StatusOK)
	if sessionCookieIn(w) != nil {
		f.t.Fatal("the password alone opened a session")
	}
	got := decodeBody[loginResp](f.t, w)
	if !got.TOTPRequired || got.Challenge == "" {
		f.t.Fatalf("login answer = %+v", got)
	}
	return got
}

func sessionCookieIn(w *httptest.ResponseRecorder) *http.Cookie {
	for _, c := range w.Result().Cookies() {
		if c.Name == sessionCookie && c.Value != "" {
			return c
		}
	}
	return nil
}

func TestTwoStepSignIn(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	if body := f.do("GET", "/api/totp", nil, withCookie(c)).Body.String(); !strings.Contains(body, `"enabled":false`) {
		t.Fatalf("totp before setup = %s", body)
	}
	expectStatus(t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": "123456"}, withCookie(c)), http.StatusConflict)
	setup := decodeBody[totpSetupResp](t, f.do("POST", "/api/totp/setup", nil, withCookie(c)))
	if !totp.Valid(setup.Secret) || !strings.HasPrefix(setup.URI, "otpauth://totp/Mintyx:admin@panel.test?") || !strings.Contains(setup.URI, "secret="+setup.Secret) {
		t.Fatalf("setup = %+v", setup)
	}
	// Setting up alone changes nothing: the password still signs in by itself.
	other := sessionCookieOf(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}))
	expectError(t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": "000000"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "code")
	expectStatus(t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": f.code(setup.Secret)}, withCookie(c)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "totp.enable" {
		t.Fatalf("audit = %+v", a)
	}
	// The session that turned it on stays; one opened with the password alone ends.
	expectStatus(t, f.do("GET", "/api/clients", nil, withCookie(c)), http.StatusOK)
	expectStatus(t, f.do("GET", "/api/clients", nil, withCookie(other)), http.StatusUnauthorized)
	expectStatus(t, f.do("POST", "/api/totp/setup", nil, withCookie(c)), http.StatusConflict)

	// The password alone no longer opens a session, and the code that turned it on is spent.
	ch := f.passwordStep()
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": f.code(setup.Secret)}), http.StatusUnauthorized, codeUnauthorized, "code")
	*f.clock = f.clock.Add(totp.Period)
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": "made-up", "code": f.code(setup.Secret)}), http.StatusUnauthorized, codeUnauthorized, "challenge")
	w := f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": f.code(setup.Secret)})
	expectStatus(t, w, http.StatusNoContent)
	expectStatus(t, f.do("GET", "/api/clients", nil, withCookie(sessionCookieOf(t, w))), http.StatusOK)
	if a := f.lastAudit(); a.Action != "login.ok" || a.Detail != "two-step" {
		t.Fatalf("audit = %+v", a)
	}
	// Neither the challenge nor the code works twice.
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": f.code(setup.Secret)}), http.StatusUnauthorized, codeUnauthorized, "challenge")
	ch = f.passwordStep()
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": f.code(setup.Secret)}), http.StatusUnauthorized, codeUnauthorized, "code")
	// A code from a phone half a minute behind still counts; a challenge left five minutes does not.
	*f.clock = f.clock.Add(totp.Period)
	early, _ := totp.Code(setup.Secret, totp.Step(*f.clock)+1)
	expectStatus(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": early}), http.StatusNoContent)
	ch = f.passwordStep()
	*f.clock = f.clock.Add(challengeTTL + 2*totp.Period)
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch.Challenge, "code": f.code(setup.Secret)}), http.StatusUnauthorized, codeUnauthorized, "challenge")
}

// A session alone cannot turn two-step sign-in on: with a key of its own it would lock the admin
// out, so it takes the password too, and wrong ones count like failed sign-ins.
func TestTurningTwoStepOnTakesThePassword(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	setup := decodeBody[totpSetupResp](t, f.do("POST", "/api/totp/setup", nil, withCookie(c)))
	// No password, as older clients send, can never be right, so it does not count.
	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/totp/enable", map[string]string{"code": f.code(setup.Secret)}, withCookie(c)),
			http.StatusBadRequest, codeInvalid, "password")
	}
	for range loginMaxFailures {
		expectError(t, f.do("POST", "/api/totp/enable", map[string]string{"password": "not it", "code": f.code(setup.Secret)}, withCookie(c)),
			http.StatusBadRequest, codeInvalid, "password")
	}
	expectStatus(t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": f.code(setup.Secret)}, withCookie(c)),
		http.StatusTooManyRequests)
	expectStatus(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}), http.StatusTooManyRequests)
	if body := f.do("GET", "/api/totp", nil, withCookie(c)).Body.String(); !strings.Contains(body, `"enabled":false`) {
		t.Fatalf("totp = %s, want still off", body)
	}
	expectStatus(t, f.do("POST", "/api/totp/enable", map[string]string{"password": testPassword, "code": f.code(setup.Secret)}, withCookie(c), fromAddr("203.0.113.9:5000")),
		http.StatusNoContent)
}

// A request that passed the limiter while another one held the lock looks again once it has the
// lock, so a burst of them gets no more password guesses than the limit.
func TestQueuedPasswordChecksLookAtTheLimiterAgain(t *testing.T) {
	queued := func(t *testing.T, f *fixture, c *http.Cookie, method, path string, body any) int {
		t.Helper()
		pr, pw := io.Pipe()
		r := httptest.NewRequest(method, path, pr)
		r.Host = testHost
		r.RemoteAddr = "198.51.100.7:40000"
		r.Header.Set("X-Mintyx", "1")
		r.AddCookie(c)
		ip := f.srv.remoteIP(r)
		w := httptest.NewRecorder()
		f.srv.mu.Lock()
		done := make(chan struct{})
		go func() {
			defer close(done)
			f.srv.ServeHTTP(w, r)
		}()
		// The handler reads its body only after its first look at the limiter. The write returns
		// once the handler has read it all, so nothing may follow the object.
		raw, err := json.Marshal(body)
		if err != nil {
			f.srv.mu.Unlock()
			t.Fatal(err)
		}
		wrote := make(chan error, 1)
		go func() {
			_, err := pw.Write(raw)
			_ = pw.Close()
			wrote <- err
		}()
		select {
		case err := <-wrote:
			if err != nil {
				f.srv.mu.Unlock()
				t.Fatal(err)
			}
		case <-done:
			_ = pr.Close()
			f.srv.mu.Unlock()
			t.Fatalf("answered %d before reading the body", w.Code)
		}
		for range loginMaxFailures {
			f.srv.limiter.fail(ip, f.srv.now())
		}
		f.srv.mu.Unlock()
		<-done
		return w.Code
	}
	totpOn := func(f *fixture, c *http.Cookie) bool {
		return strings.Contains(f.do("GET", "/api/totp", nil, withCookie(c)).Body.String(), `"enabled":true`)
	}

	t.Run("turning two-step sign-in on", func(t *testing.T) {
		f := newFixture(t, nil)
		c := f.setup()
		setup := decodeBody[totpSetupResp](t, f.do("POST", "/api/totp/setup", nil, withCookie(c)))
		in := map[string]string{"password": testPassword, "code": f.code(setup.Secret)}
		if got := queued(t, f, c, "POST", "/api/totp/enable", in); got != http.StatusTooManyRequests {
			t.Fatalf("status = %d, want 429", got)
		}
		if totpOn(f, c) {
			t.Fatal("two-step sign-in was turned on")
		}
	})
	t.Run("turning it off", func(t *testing.T) {
		f := newFixture(t, nil)
		c := f.setup()
		secret := f.enableTOTP(c)
		in := map[string]string{"password": testPassword, "code": f.code(secret)}
		if got := queued(t, f, c, "POST", "/api/totp/disable", in); got != http.StatusTooManyRequests {
			t.Fatalf("status = %d, want 429", got)
		}
		if !totpOn(f, c) {
			t.Fatal("two-step sign-in was turned off")
		}
	})
	t.Run("changing the password", func(t *testing.T) {
		f := newFixture(t, nil)
		c := f.setup()
		in := map[string]string{"current": testPassword, "new": "a brand new password"}
		if got := queued(t, f, c, "PUT", "/api/password", in); got != http.StatusTooManyRequests {
			t.Fatalf("status = %d, want 429", got)
		}
		expectStatus(t, f.do("GET", "/api/totp", nil, withCookie(c)), http.StatusOK)
	})
}

// A failed sign-in keeps what was typed as the user name only when it is the admin's: anything
// else may be the password, typed into the wrong box.
func TestFailedSignInKeepsOnlyTheAdminsName(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.do("POST", "/api/login", map[string]string{"username": "correct horse battery", "password": ""})
	if a := f.lastAudit(); a.Action != "login.fail" || a.Target != "" || a.Detail != "unknown user name" {
		t.Fatalf("audit = %+v", a)
	}
	if body := f.do("GET", "/api/audit?limit=10", nil, withCookie(c)).Body.String(); strings.Contains(body, "horse") {
		t.Fatalf("audit keeps the typed name: %s", body)
	}
	f.do("POST", "/api/login", map[string]string{"username": testUser, "password": "wrong"})
	if a := f.lastAudit(); a.Action != "login.fail" || a.Target != testUser || a.Detail != "" {
		t.Fatalf("audit = %+v", a)
	}
}

func TestTwoStepCodesCountAsFailedSignIns(t *testing.T) {
	f := newFixture(t, nil)
	secret := f.enableTOTP(f.setup())
	wrong := func(ch string) *httptest.ResponseRecorder {
		right := f.code(secret)
		bad := "000000"
		if right == bad {
			bad = "111111"
		}
		return f.do("POST", "/api/login/totp", map[string]string{"challenge": ch, "code": bad})
	}
	// A challenge takes three tries.
	ch := f.passwordStep().Challenge
	for range challengeTries {
		expectError(t, wrong(ch), http.StatusUnauthorized, codeUnauthorized, "code")
	}
	if a := f.lastAudit(); a.Action != "login.fail" || a.Detail != "wrong two-step code" {
		t.Fatalf("audit = %+v", a)
	}
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch, "code": f.code(secret)}), http.StatusUnauthorized, codeUnauthorized, "challenge")
	// The right password does not clear the count, so wrong codes lock the address out like
	// wrong passwords do, even for the right code.
	ch = f.passwordStep().Challenge
	for range loginMaxFailures - challengeTries {
		expectStatus(t, wrong(ch), http.StatusUnauthorized)
	}
	ch2 := f.do("POST", "/api/login/totp", map[string]string{"challenge": ch, "code": f.code(secret)})
	expectStatus(t, ch2, http.StatusTooManyRequests)
	expectStatus(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}), http.StatusTooManyRequests)
	// Another address is not locked out.
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}, fromAddr("203.0.113.9:5000"))
	expectStatus(t, w, http.StatusOK)
}

func TestTurningTwoStepOff(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	secret := f.enableTOTP(c)
	expectError(t, f.do("POST", "/api/totp/disable", map[string]string{"password": "wrong password!", "code": f.code(secret)}, withCookie(c)), http.StatusBadRequest, codeInvalid, "password")
	expectError(t, f.do("POST", "/api/totp/disable", map[string]string{"password": testPassword, "code": "12345"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "code")
	expectStatus(t, f.do("POST", "/api/totp/disable", map[string]string{"password": testPassword, "code": f.code(secret)}, withCookie(c)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "totp.disable" {
		t.Fatalf("audit = %+v", a)
	}
	expectStatus(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}), http.StatusNoContent)

	// `mintyx reset-password -disable-totp`, for a lost phone. A sign-in halfway through the
	// two steps then has to start over with the password.
	f.enableTOTP(c)
	ch := f.passwordStep().Challenge
	if on, err := TOTPEnabled(t.Context(), f.st); err != nil || !on {
		t.Fatalf("enabled = %v, %v", on, err)
	}
	if was, err := DisableTOTP(t.Context(), f.st); err != nil || !was {
		t.Fatalf("DisableTOTP = %v, %v", was, err)
	}
	if a := f.lastAudit(); a.Action != "totp.disable" || a.Detail != "reset-password" {
		t.Fatalf("audit = %+v", a)
	}
	if was, _ := DisableTOTP(t.Context(), f.st); was {
		t.Fatal("DisableTOTP says it was on twice")
	}
	expectError(t, f.do("POST", "/api/login/totp", map[string]string{"challenge": ch, "code": f.code(secret)}), http.StatusUnauthorized, codeUnauthorized, "challenge")
	expectStatus(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}), http.StatusNoContent)
}

func bearer(tok string) reqOpt { return withHeader("Authorization", "Bearer "+tok) }

func TestAPITokens(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	create := func(name, scope string) tokenDTO {
		t.Helper()
		w := f.do("POST", "/api/tokens", map[string]string{"name": name, "scope": scope}, withCookie(c))
		expectStatus(t, w, http.StatusCreated)
		return decodeBody[tokenDTO](t, w)
	}
	ro := create("monitor", "read")
	rw := create("deploy", "write")
	if !strings.HasPrefix(ro.Token, tokenPrefix) || ro.Scope != model.TokenRead || ro.LastUsedAt != nil {
		t.Fatalf("created = %+v", ro)
	}
	if a := f.lastAudit(); a.Action != "token.create" || a.Target != "deploy" || a.Detail != "write" {
		t.Fatalf("audit = %+v", a)
	}
	expectError(t, f.do("POST", "/api/tokens", map[string]string{"name": "deploy", "scope": "read"}, withCookie(c)), http.StatusConflict, codeConflict, "name")
	expectError(t, f.do("POST", "/api/tokens", map[string]string{"name": "x", "scope": "admin"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "scope")
	expectError(t, f.do("POST", "/api/tokens", map[string]string{"name": " ", "scope": "read"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "name")

	// Only the hash is kept, and the list never shows the token again.
	stored, err := f.st.ListAPITokens(t.Context())
	if err != nil || len(stored) != 2 || stored[0].Hash != tokenHash(ro.Token) || strings.Contains(stored[0].Hash, ro.Token[len(tokenPrefix):]) {
		t.Fatalf("stored = %+v, %v", stored, err)
	}
	if body := f.do("GET", "/api/tokens", nil, withCookie(c)).Body.String(); strings.Contains(body, ro.Token) || strings.Contains(body, `"token"`) {
		t.Fatalf("list shows a token: %s", body)
	}

	// A read-only token reads, and gets 403 for a write, which is logged.
	expectStatus(t, f.do("GET", "/api/clients", nil, bearer(ro.Token)), http.StatusOK)
	expectError(t, f.do("POST", "/api/clients", map[string]string{"name": "x"}, bearer(ro.Token), noMintyx()), http.StatusForbidden, codeForbidden, "")
	if a := f.lastAudit(); a.Action != "token.refused" || a.Actor != "token:monitor" || a.Target != "POST /api/clients" {
		t.Fatalf("audit = %+v", a)
	}
	if cs, _ := f.st.ListClients(t.Context()); len(cs) != 0 {
		t.Fatalf("the read-only token made %v", cs)
	}
	if got, _ := f.st.APITokenByHash(t.Context(), tokenHash(ro.Token)); got.LastUsedAt == nil || !got.LastUsedAt.Equal(*f.clock) {
		t.Fatalf("last used = %v", got.LastUsedAt)
	}

	// A read-write token writes without the X-Mintyx header, and the log names it.
	expectStatus(t, f.do("POST", "/api/clients", map[string]string{"name": "phone"}, bearer(rw.Token), noMintyx()), http.StatusCreated)
	if a := f.lastAudit(); a.Action != "client.create" || a.Actor != "token:deploy" {
		t.Fatalf("audit = %+v", a)
	}
	// A change whose handler logs nothing of its own is logged for the token all the same.
	expectStatus(t, f.do("PUT", "/api/graph/layout", map[string]any{"positions": nil}, bearer(rw.Token)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "api.call" || a.Target != "PUT /api/graph/layout" || a.Detail != "204" || a.Actor != "token:deploy" {
		t.Fatalf("audit = %+v", a)
	}
	if body := f.do("GET", "/api/audit", nil, withCookie(c)).Body.String(); !strings.Contains(body, `"actor":"token:deploy"`) || !strings.Contains(body, `"actor":""`) {
		t.Fatalf("audit list = %s", body)
	}
	// Another site's page still cannot use a token, sent along or not.
	expectStatus(t, f.do("POST", "/api/clients", map[string]string{"name": "x"}, bearer(rw.Token), withHeader("Origin", "https://evil.example")), http.StatusForbidden)

	// Tokens do not reach the password, two-step sign-in or the tokens themselves.
	for _, call := range [][2]string{{"GET", "/api/tokens"}, {"POST", "/api/tokens"}, {"PUT", "/api/password"}, {"POST", "/api/totp/setup"}} {
		expectStatus(t, f.do(call[0], call[1], map[string]string{"name": "x", "scope": "write"}, bearer(rw.Token)), http.StatusForbidden)
	}

	// A request with a token is judged by it, even with a good cookie; other schemes, such as
	// a proxy's Basic credentials, leave the cookie in charge.
	expectStatus(t, f.do("GET", "/api/clients", nil, bearer("mtx_nope"), withCookie(c)), http.StatusUnauthorized)
	expectStatus(t, f.do("GET", "/api/clients", nil, withHeader("Authorization", "Basic YWRtaW46eA=="), withCookie(c)), http.StatusOK)

	// Last used is written at most once a minute.
	*f.clock = f.clock.Add(30 * time.Second)
	expectStatus(t, f.do("GET", "/api/clients", nil, bearer(ro.Token)), http.StatusOK)
	if got, _ := f.st.APITokenByHash(t.Context(), tokenHash(ro.Token)); !got.LastUsedAt.Equal(f.clock.Add(-30 * time.Second)) {
		t.Fatalf("last used after 30s = %v", got.LastUsedAt)
	}

	expectStatus(t, f.do("DELETE", "/api/tokens/"+itoa(ro.ID), nil, withCookie(c)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "token.revoke" || a.Target != "monitor" {
		t.Fatalf("audit = %+v", a)
	}
	expectStatus(t, f.do("GET", "/api/clients", nil, bearer(ro.Token)), http.StatusUnauthorized)
	expectStatus(t, f.do("DELETE", "/api/tokens/"+itoa(ro.ID), nil, withCookie(c)), http.StatusNotFound)
}

func TestCreateAPITokenDirect(t *testing.T) {
	f := newFixture(t, nil)
	ctx := t.Context()

	// Refuses to create a token before the panel has an admin account.
	if _, _, err := CreateAPIToken(ctx, f.st, "Myntra", model.TokenWrite); !errors.Is(err, ErrNoAdmin) {
		t.Fatalf("CreateAPIToken before setup = %v, want ErrNoAdmin", err)
	}

	c := f.setup()

	// First token keeps the requested name; duplicates get " 2", " 3", …
	t1, sec1, err := CreateAPIToken(ctx, f.st, "Myntra", model.TokenWrite)
	if err != nil {
		t.Fatalf("CreateAPIToken 1: %v", err)
	}
	if t1.Name != "Myntra" || t1.Scope != model.TokenWrite || !strings.HasPrefix(sec1, tokenPrefix) || t1.Hash != tokenHash(sec1) {
		t.Fatalf("token 1 = %+v, secret %q", t1, sec1)
	}
	if a := f.lastAudit(); a.Action != "token.create" || a.Target != "Myntra" || a.Detail != "write" || a.Actor != "cli" {
		t.Fatalf("audit = %+v, want token.create for Myntra by cli", a)
	}
	if a := f.lastAudit(); strings.Contains(a.Detail, sec1) || strings.Contains(a.Target, sec1) {
		t.Fatalf("secret leaked into audit: %+v", a)
	}

	// Works immediately against the already-running panel without restarting it.
	expectStatus(t, f.do("GET", "/api/status", nil, bearer(sec1)), http.StatusOK)
	expectStatus(t, f.do("POST", "/api/clients", map[string]string{"name": "Myntra"}, bearer(sec1), noMintyx()), http.StatusCreated)
	expectStatus(t, f.do("GET", "/api/tokens", nil, bearer(sec1)), http.StatusForbidden)

	t2, sec2, err := CreateAPIToken(ctx, f.st, "Myntra", model.TokenRead)
	if err != nil || t2.Name != "Myntra 2" || t2.Scope != model.TokenRead || sec2 == sec1 {
		t.Fatalf("token 2 = %+v, err %v; want Myntra 2 read", t2, err)
	}
	expectStatus(t, f.do("GET", "/api/status", nil, bearer(sec2)), http.StatusOK)
	expectStatus(t, f.do("POST", "/api/clients", map[string]string{"name": "nope"}, bearer(sec2), noMintyx()), http.StatusForbidden)

	t3, _, err := CreateAPIToken(ctx, f.st, "Myntra", model.TokenWrite)
	if err != nil || t3.Name != "Myntra 3" {
		t.Fatalf("token 3 = %+v, err %v; want Myntra 3", t3, err)
	}
	// Revoking Myntra 2 frees that slot again.
	expectStatus(t, f.do("DELETE", "/api/tokens/"+itoa(t2.ID), nil, withCookie(c)), http.StatusNoContent)
	t4, _, err := CreateAPIToken(ctx, f.st, "Myntra", model.TokenWrite)
	if err != nil || t4.Name != "Myntra 2" {
		t.Fatalf("token 4 = %+v, err %v; want Myntra 2", t4, err)
	}

	// Long name at maxNameRunes still unique-ifies within the limit.
	longName := strings.Repeat("a", maxNameRunes)
	if _, _, err := CreateAPIToken(ctx, f.st, longName, model.TokenWrite); err != nil {
		t.Fatalf("long name 1: %v", err)
	}
	tLong2, _, err := CreateAPIToken(ctx, f.st, longName, model.TokenWrite)
	if err != nil || len([]rune(tLong2.Name)) > maxNameRunes || !strings.HasSuffix(tLong2.Name, " 2") {
		t.Fatalf("long name 2 = %q, err %v", tLong2.Name, err)
	}

	// Invalid scope and empty name are rejected.
	if _, _, err := CreateAPIToken(ctx, f.st, " ", model.TokenWrite); err == nil {
		t.Fatal("empty name was accepted")
	}
	if _, _, err := CreateAPIToken(ctx, f.st, "x", "admin"); err == nil {
		t.Fatal("invalid scope was accepted")
	}

	// Enforces the 50-token cap.
	ts, _ := f.st.ListAPITokens(ctx)
	for i := len(ts); i < maxTokens; i++ {
		if _, _, err := CreateAPIToken(ctx, f.st, "bulk", model.TokenRead); err != nil {
			t.Fatalf("fill %d: %v", i, err)
		}
	}
	if _, _, err := CreateAPIToken(ctx, f.st, "one-more", model.TokenWrite); !errors.Is(err, ErrTooManyTokens) {
		t.Fatalf("51st token = %v, want ErrTooManyTokens", err)
	}
}
