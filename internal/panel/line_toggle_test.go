package panel

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"reflect"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func (f *fixture) auditCount() int {
	f.t.Helper()
	entries, err := f.st.ListAudit(f.t.Context(), 1000, 0)
	if err != nil {
		f.t.Fatal(err)
	}
	return len(entries)
}

func TestLineEnableDisable(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	line := f.createLineAt(c, "edge", 443)
	path := "/api/lines/" + itoa(line.ID)
	stored := func() model.Line {
		t.Helper()
		l, err := f.st.GetLine(t.Context(), line.ID)
		if err != nil {
			t.Fatal(err)
		}
		return l
	}
	was := stored()

	syncs := f.eng.syncCount()
	expectStatus(t, f.do("POST", path+"/disable", nil, withCookie(c)), http.StatusNoContent)
	got := stored()
	if got.Enabled {
		t.Fatal("line still enabled after disable")
	}
	got.Enabled = true
	if !reflect.DeepEqual(got, was) {
		t.Fatalf("disable changed more than enabled:\n got %+v\nwant %+v", got, was)
	}
	if a := f.lastAudit(); a.Action != "line.disable" || a.Target != "edge" || a.Detail != "" {
		t.Fatalf("audit = %+v", a)
	}
	if n := f.eng.syncCount(); n != syncs+1 {
		t.Fatalf("syncs = %d, want %d", n, syncs+1)
	}

	// Asking again changes nothing, syncs nothing and logs nothing.
	entries, syncs := f.auditCount(), f.eng.syncCount()
	expectStatus(t, f.do("POST", path+"/disable", nil, withCookie(c)), http.StatusNoContent)
	if stored().Enabled || f.auditCount() != entries || f.eng.syncCount() != syncs {
		t.Fatal("a second disable did something")
	}

	expectStatus(t, f.do("POST", path+"/enable", nil, withCookie(c)), http.StatusNoContent)
	if got := stored(); !reflect.DeepEqual(got, was) {
		t.Fatalf("after enable:\n got %+v\nwant %+v", got, was)
	}
	if a := f.lastAudit(); a.Action != "line.enable" || a.Target != "edge" {
		t.Fatalf("audit = %+v", a)
	}
	entries = f.auditCount()
	expectStatus(t, f.do("POST", path+"/enable", nil, withCookie(c)), http.StatusNoContent)
	if !stored().Enabled || f.auditCount() != entries {
		t.Fatal("a second enable did something")
	}

	// An unknown line is the usual 404; an unknown route says so in its message, as panels
	// from before these endpoints answer them.
	message := func(w *httptest.ResponseRecorder) string {
		t.Helper()
		var b errorBody
		if err := json.Unmarshal(w.Body.Bytes(), &b); err != nil {
			t.Fatal(err)
		}
		return b.Error.Message
	}
	for _, p := range []string{"/api/lines/999/enable", "/api/lines/999/disable", "/api/lines/x/enable"} {
		w := f.do("POST", p, nil, withCookie(c))
		expectError(t, w, http.StatusNotFound, codeNotFound, "")
		if m := message(w); m != "not found" {
			t.Fatalf("%s: message %q", p, m)
		}
	}
	w := f.do("POST", path+"/pause", nil, withCookie(c))
	expectError(t, w, http.StatusNotFound, codeNotFound, "")
	if m := message(w); m != "no such endpoint" {
		t.Fatalf("unknown route: message %q", m)
	}
	expectStatus(t, f.do("POST", path+"/disable", nil), http.StatusUnauthorized)
	expectStatus(t, f.do("POST", path+"/disable", nil, withCookie(c), noMintyx()), http.StatusForbidden)
}

func TestLineToggleByToken(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	line := f.createLineAt(c, "edge", 443)
	path := "/api/lines/" + itoa(line.ID)
	token := func(name, scope string) string {
		t.Helper()
		w := f.do("POST", "/api/tokens", map[string]string{"name": name, "scope": scope, "password": testPassword}, withCookie(c))
		expectStatus(t, w, http.StatusCreated)
		return decodeBody[tokenDTO](t, w).Token
	}
	ro, rw := token("monitor", "read"), token("Myntra", "write")

	expectError(t, f.do("POST", path+"/disable", nil, bearer(ro), noMintyx()), http.StatusForbidden, codeForbidden, "")
	if a := f.lastAudit(); a.Action != "token.refused" || a.Target != "POST /api/lines/{id}/disable" || a.Actor != "token:monitor" {
		t.Fatalf("audit = %+v", a)
	}
	if l, _ := f.st.GetLine(t.Context(), line.ID); !l.Enabled {
		t.Fatal("a read-only token switched the line off")
	}

	expectStatus(t, f.do("POST", path+"/disable", nil, bearer(rw), noMintyx()), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "line.disable" || a.Target != "edge" || a.Actor != "token:Myntra" {
		t.Fatalf("audit = %+v", a)
	}
	// A token's call that changes nothing is still logged, as every token write is.
	expectStatus(t, f.do("POST", path+"/disable", nil, bearer(rw), noMintyx()), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "api.call" || a.Detail != "204" || a.Actor != "token:Myntra" {
		t.Fatalf("audit = %+v", a)
	}
}

// The toggles check and apply a change as a PUT that only flips enabled does.
func TestLineToggleChecksLikeAPut(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	naive := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("naive", 18443), withCookie(c)))
	front := decodeBody[lineDTO](t, f.do("POST", "/api/lines", frontLine("front", naive.ID, "n.example.com"), withCookie(c)))
	enabled := func(id int64) bool {
		t.Helper()
		l, err := f.st.GetLine(t.Context(), id)
		if err != nil {
			t.Fatal(err)
		}
		return l.Enabled
	}

	entries := f.auditCount()
	expectError(t, f.do("POST", "/api/lines/"+itoa(naive.ID)+"/disable", nil, withCookie(c)), http.StatusConflict, codeConflict, "enabled")
	if !enabled(naive.ID) || f.auditCount() != entries {
		t.Fatal("a refused disable changed something")
	}

	expectStatus(t, f.do("POST", "/api/lines/"+itoa(front.ID)+"/disable", nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("POST", "/api/lines/"+itoa(naive.ID)+"/disable", nil, withCookie(c)), http.StatusNoContent)
	expectError(t, f.do("POST", "/api/lines/"+itoa(front.ID)+"/enable", nil, withCookie(c)), http.StatusBadRequest, codeInvalid, "reality.targetLineId")

	f.eng.withCaddy(nil)
	expectError(t, f.do("POST", "/api/lines/"+itoa(naive.ID)+"/enable", nil, withCookie(c)), http.StatusConflict, codeConflict, "protocol")
	if enabled(naive.ID) {
		t.Fatal("a Naive line was switched on without Caddy")
	}
}

func TestLineToggleXrayRefusal(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	line := f.createLineAt(c, "edge", 443)
	path := "/api/lines/" + itoa(line.ID)
	expectStatus(t, f.do("POST", path+"/disable", nil, withCookie(c)), http.StatusNoContent)

	f.eng.refuseWhen(func(ctx context.Context) (string, bool) {
		l, _ := f.st.GetLine(ctx, line.ID)
		return "certificate gone", l.Enabled
	})
	expectError(t, f.do("POST", path+"/enable", nil, withCookie(c)), http.StatusBadRequest, codeInvalid, "line")
	if l, _ := f.st.GetLine(t.Context(), line.ID); l.Enabled {
		t.Fatal("the line Xray refused stayed on")
	}

	// Other engine failures keep the change and say 502.
	f.eng.refuseWhen(nil)
	f.eng.failSync(errors.New("xray binary not found"))
	expectError(t, f.do("POST", path+"/enable", nil, withCookie(c)), http.StatusBadGateway, codeEngine, "")
	if l, _ := f.st.GetLine(t.Context(), line.ID); !l.Enabled {
		t.Fatal("a non-refusal engine failure took the change back")
	}
	if a := f.lastAudit(); a.Action != "line.enable" {
		t.Fatalf("audit = %+v", a)
	}
}
