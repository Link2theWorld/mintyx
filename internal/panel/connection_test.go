package panel

import (
	"context"
	"encoding/base64"
	"net/http"
	"reflect"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestConnectionSettings(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	got := decodeBody[connectionDTO](t, f.do("GET", "/api/settings/connection", nil, withCookie(c)))
	if got != (connectionDTO{DefaultConnIdle: 180, DefaultHandshake: 4}) {
		t.Fatalf("defaults = %+v", got)
	}

	syncs := f.eng.syncCount()
	w := f.do("PUT", "/api/settings/connection", map[string]any{"connIdle": 600, "handshake": 8}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[connectionDTO](t, w); got.ConnIdle != 600 || got.Handshake != 8 || got.DefaultConnIdle != 180 {
		t.Fatalf("saved = %+v", got)
	}
	if f.eng.syncCount() != syncs+1 {
		t.Error("the new values did not reach Xray")
	}
	if p, _ := f.st.ConnPolicy(t.Context()); p != (model.ConnPolicy{ConnIdle: 600, Handshake: 8}) {
		t.Fatalf("stored = %+v", p)
	}
	if a := f.lastAudit(); a.Action != "settings.connection" || a.Detail != "connIdle default (180s) → 600s; handshake default (4s) → 8s" {
		t.Fatalf("audit = %+v", a)
	}

	for _, tc := range []struct {
		body  map[string]any
		field string
	}{
		{map[string]any{"connIdle": 5}, "connIdle"},
		{map[string]any{"connIdle": 86401}, "connIdle"},
		{map[string]any{"connIdle": -1}, "connIdle"},
		{map[string]any{"handshake": 61}, "handshake"},
		{map[string]any{"handshake": -1}, "handshake"},
	} {
		expectError(t, f.do("PUT", "/api/settings/connection", tc.body, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
	}

	// Values Xray refuses are not kept.
	f.eng.refuseWhen(func(ctx context.Context) (string, bool) {
		p, _ := f.st.ConnPolicy(ctx)
		return "bad policy", p.ConnIdle == 300
	})
	expectError(t, f.do("PUT", "/api/settings/connection", map[string]any{"connIdle": 300}, withCookie(c)), http.StatusBadRequest, codeInvalid, "connection")
	if p, _ := f.st.ConnPolicy(t.Context()); p != (model.ConnPolicy{ConnIdle: 600, Handshake: 8}) {
		t.Fatalf("refused values were kept: %+v", p)
	}

	// 0 goes back to the defaults.
	expectStatus(t, f.do("PUT", "/api/settings/connection", map[string]any{"connIdle": 0, "handshake": 0}, withCookie(c)), http.StatusOK)
	if p, _ := f.st.ConnPolicy(t.Context()); p != (model.ConnPolicy{}) {
		t.Fatalf("stored = %+v, want the defaults", p)
	}
}

func TestExitSockopt(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	tuned := map[string]any{"tcpFastOpen": true, "keepAliveIdle": 30, "keepAliveInterval": 0, "congestion": "bbr"}
	w := f.do("POST", "/api/exits", map[string]any{"name": "A", "link": realityLink("203.0.113.7", 443, "A"), "sockopt": tuned}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	a := decodeBody[exitDTO](t, w)
	want := sockoptDTO{TCPFastOpen: true, KeepAliveIdle: 30, Congestion: "bbr", SendRTT: new(false)}
	if !reflect.DeepEqual(a.Sockopt, want) {
		t.Fatalf("created sockopt = %+v", a.Sockopt)
	}
	if got := f.lastAudit(); got.Detail != "vless reality 203.0.113.7:443; TCP fast open, keepalive idle 30s, bbr" {
		t.Fatalf("audit = %+v", got)
	}
	stored := func() model.ExitSockopt {
		e, err := f.st.GetExit(t.Context(), a.ID)
		if err != nil {
			t.Fatal(err)
		}
		return e.Sockopt
	}

	// Left out, the options stay; a new link of the same kind keeps them too.
	path := "/api/exits/" + itoa(a.ID)
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "A2"}, withCookie(c)), http.StatusOK)
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "A2", "link": realityLink("203.0.113.8", 443, "A")}, withCookie(c)), http.StatusOK)
	if got := stored(); got != want.model(model.ExitSockopt{}) {
		t.Fatalf("stored = %+v", got)
	}
	cp := decodeBody[exitDTO](t, f.do("POST", "/api/exits/"+itoa(a.ID)+"/copy", nil, withCookie(c)))
	if !reflect.DeepEqual(cp.Sockopt, want) {
		t.Fatalf("copy sockopt = %+v", cp.Sockopt)
	}

	for _, tc := range []struct {
		sockopt map[string]any
		field   string
	}{
		{map[string]any{"congestion": "vegas"}, "sockopt.congestion"},
		{map[string]any{"keepAliveIdle": 40000}, "sockopt.keepAliveIdle"},
		{map[string]any{"keepAliveInterval": -1}, "sockopt.keepAliveInterval"},
	} {
		expectError(t, f.do("PUT", path, map[string]any{"name": "A2", "sockopt": tc.sockopt}, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
	}
	// Hysteria2 runs over UDP: asking for TCP options is an error, and a link that turns the
	// exit into one drops the options it had.
	expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "H", "link": hy2Link, "sockopt": tuned}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "sockopt")
	expectStatus(t, f.do("POST", "/api/exits", map[string]any{"name": "H", "link": hy2Link, "sockopt": map[string]any{}}, withCookie(c)), http.StatusCreated)
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "A2", "link": hy2Link}, withCookie(c)), http.StatusOK)
	if got := stored(); !got.IsZero() {
		t.Fatalf("a UDP exit kept TCP options: %+v", got)
	}

	// Clearing them is logged.
	expectStatus(t, f.do("PUT", "/api/exits/"+itoa(cp.ID), map[string]any{"name": cp.Name, "sockopt": map[string]any{}}, withCookie(c)), http.StatusOK)
	if got := f.lastAudit(); got.Action != "exit.update" || got.Detail != "default TCP options" {
		t.Fatalf("audit = %+v", got)
	}
}

// Only a Shadowsocks 2022 exit can be told how far away visitors are. A client from before the
// switch sends the other options back without it, which leaves it as it was.
func TestExitIsToldVisitorsDistance(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	ss := "ss://" + base64.RawURLEncoding.EncodeToString([]byte("2022-blake3-aes-128-gcm:"+base64.StdEncoding.EncodeToString(make([]byte, 16)))) + "@203.0.113.9:8388"
	w := f.do("POST", "/api/exits", map[string]any{"name": "landing", "link": ss, "sockopt": map[string]any{"sendRtt": true}}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	a := decodeBody[exitDTO](t, w)
	if a.Sockopt.SendRTT == nil || !*a.Sockopt.SendRTT {
		t.Fatalf("created = %s", w.Body)
	}
	if got := f.lastAudit(); !strings.HasSuffix(got.Detail, "; TCP told visitors' distance") {
		t.Fatalf("audit = %+v", got)
	}
	path := "/api/exits/" + itoa(a.ID)
	sends := func() bool {
		t.Helper()
		e, err := f.st.GetExit(t.Context(), a.ID)
		if err != nil {
			t.Fatal(err)
		}
		return e.Sockopt.SendRTT
	}
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "landing", "sockopt": map[string]any{"tcpFastOpen": true}}, withCookie(c)), http.StatusOK)
	if !sends() {
		t.Error("options without the switch turned it off")
	}
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "landing", "sockopt": map[string]any{"sendRtt": false}}, withCookie(c)), http.StatusOK)
	if sends() {
		t.Error("it was not turned off")
	}

	expectStatus(t, f.do("PUT", path, map[string]any{"name": "landing", "sockopt": map[string]any{"sendRtt": true}}, withCookie(c)), http.StatusOK)
	reality := realityLink("203.0.113.7", 443, "A")
	expectError(t, f.do("PUT", path, map[string]any{"name": "landing", "link": reality, "sockopt": map[string]any{"sendRtt": true}}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "sockopt.sendRtt")
	expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "R", "link": reality, "sockopt": map[string]any{"sendRtt": true}}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "sockopt.sendRtt")
	if !sends() {
		t.Error("a refused change turned it off")
	}
	// A link that turns the exit into one with no place for it takes the switch away, quietly.
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "landing", "link": reality}, withCookie(c)), http.StatusOK)
	if sends() {
		t.Error("a REALITY exit is still to be told")
	}
}

// TCP options Xray refuses on a wired exit are undone like a refused link.
func TestRefusedExitSockoptIsRolledBack(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	line := f.createLineAt(c, "entry", 443)
	a := f.createExit(c, "A", realityLink("203.0.113.7", 443, "A"))
	expectStatus(t, f.do("PUT", "/api/routing", map[string]any{"lines": []any{map[string]any{"id": line.ID, "exitId": a.ID}}}, withCookie(c)), http.StatusOK)
	f.eng.refuseWhen(func(ctx context.Context) (string, bool) {
		e, _ := f.st.GetExit(ctx, a.ID)
		return "tcpcongestion", e.Sockopt.Congestion == "reno"
	})
	w := f.do("PUT", "/api/exits/"+itoa(a.ID), map[string]any{"name": "A renamed", "sockopt": map[string]any{"congestion": "reno"}}, withCookie(c))
	expectError(t, w, http.StatusBadRequest, codeInvalid, "sockopt")
	e, _ := f.st.GetExit(t.Context(), a.ID)
	if e.Name != "A" || !e.Sockopt.IsZero() {
		t.Fatalf("refused edit left changes: %+v", e)
	}
}
