package panel

import (
	"context"
	"fmt"
	"net/http"
	"reflect"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func (f *fixture) createRule(c *http.Cookie, body map[string]any) ruleDTO {
	f.t.Helper()
	w := f.do("POST", "/api/rules", body, withCookie(c))
	expectStatus(f.t, w, http.StatusCreated)
	return decodeBody[ruleDTO](f.t, w)
}

func (f *fixture) lastAudit() model.AuditEntry {
	f.t.Helper()
	entries, err := f.st.ListAudit(f.t.Context(), 1, 0)
	if err != nil || len(entries) == 0 {
		f.t.Fatalf("audit: %v %v", entries, err)
	}
	return entries[0]
}

func ruleIDList(rules []ruleDTO) []int64 {
	out := make([]int64, len(rules))
	for i, r := range rules {
		out[i] = r.ID
	}
	return out
}

func TestRuleCreateNormalizesAndLists(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	a, b := f.createClient(c, "phone", 0), f.createClient(c, "laptop", 0)
	line := f.createLineAt(c, "tokyo", 443)
	exit := f.createExit(c, "osaka", ssLink)

	syncs := f.eng.syncCount()
	got := f.createRule(c, map[string]any{
		"name":      " ai sites ",
		"clientIds": []int64{b.ID, a.ID, b.ID},
		"lineIds":   []int64{line.ID},
		"domains":   []string{" Example.COM. ", "geosite:OpenAI", "", "domain:example.com", `regexp:^cdn[0-9]+\.example\.org$`},
		"ips":       []string{"10.1.2.3/8", "GEOIP:CN", "geoip:!telegram", "::ffff:192.0.2.1"},
		"network":   "udp, tcp",
		"protocols": []string{"TLS", "http", "tls"},
		"sources":   []string{"198.51.100.0/24"},
		"action":    "exit",
		"exitId":    exit.ID,
	})
	want := ruleDTO{
		ID: got.ID, Name: "ai sites", Enabled: true, ClientIDs: []int64{a.ID, b.ID}, LineIDs: []int64{line.ID},
		Domains:   []string{"domain:example.com", "geosite:openai", `regexp:^cdn[0-9]+\.example\.org$`},
		IPs:       []string{"10.0.0.0/8", "geoip:cn", "geoip:!telegram", "192.0.2.1"},
		Network:   "tcp,udp",
		Protocols: []string{"http", "tls"},
		Sources:   []string{"198.51.100.0/24"},
		Action:    model.RuleExit, ExitID: &exit.ID, CreatedAt: got.CreatedAt,
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("created\n%+v\nwant\n%+v", got, want)
	}
	if f.eng.syncCount() != syncs+1 {
		t.Error("creating a rule did not apply it")
	}
	if e := f.lastAudit(); e.Action != "rule.create" || e.Target != "ai sites" || !strings.HasSuffix(e.Detail, "→ exit osaka") {
		t.Errorf("audit = %+v", e)
	}

	// A rule for everyone keeps null lists; exitId is ignored unless the action is exit.
	other := f.createRule(c, map[string]any{"network": "udp", "action": "block", "exitId": exit.ID})
	if other.ClientIDs != nil || other.LineIDs != nil || other.ExitID != nil || other.Domains == nil {
		t.Fatalf("rule for everyone = %+v", other)
	}
	list := decodeBody[rulesDTO](t, f.do("GET", "/api/rules", nil, withCookie(c)))
	if !reflect.DeepEqual(ruleIDList(list.Rules), []int64{got.ID, other.ID}) || list.FallbackExitID != nil {
		t.Fatalf("list = %+v", list)
	}

	// Deleting every visitor a rule names leaves it matching no one, shown as an empty list.
	expectStatus(t, f.do("DELETE", fmt.Sprintf("/api/clients/%d", a.ID), nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("DELETE", fmt.Sprintf("/api/clients/%d", b.ID), nil, withCookie(c)), http.StatusNoContent)
	list = decodeBody[rulesDTO](t, f.do("GET", "/api/rules", nil, withCookie(c)))
	if ids := list.Rules[0].ClientIDs; ids == nil || len(ids) != 0 {
		t.Fatalf("rule whose visitors are gone has clientIds %v, want []", ids)
	}
}

func TestUpdateRulePreservesEmptyClientScope(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	phone := f.createClient(c, "phone", 0)
	r := f.createRule(c, map[string]any{"name": "phone only", "action": "block", "clientIds": []int64{phone.ID}})
	path := "/api/rules/" + itoa(r.ID)
	empty := map[string]any{"action": "block", "clientIds": []int64{}}
	expectError(t, f.do("POST", "/api/rules", empty, withCookie(c)), http.StatusBadRequest, codeInvalid, "clientIds")
	expectError(t, f.do("PUT", path, empty, withCookie(c)), http.StatusBadRequest, codeInvalid, "clientIds")
	expectStatus(t, f.do("DELETE", "/api/clients/"+itoa(phone.ID), nil, withCookie(c)), http.StatusNoContent)
	current := decodeBody[rulesDTO](t, f.do("GET", "/api/rules", nil, withCookie(c))).Rules[0]
	if current.ClientIDs == nil || len(current.ClientIDs) != 0 {
		t.Fatalf("orphaned scope = %#v, want []", current.ClientIDs)
	}
	for _, enabled := range []bool{false, true} {
		body := map[string]any{"name": "renamed", "action": current.Action, "clientIds": current.ClientIDs, "enabled": enabled}
		w := f.do("PUT", path, body, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		got := decodeBody[ruleDTO](t, w)
		if got.ClientIDs == nil || len(got.ClientIDs) != 0 || got.Enabled != enabled || got.Name != "renamed" {
			t.Fatalf("updated rule = %+v, want empty non-null client scope and enabled=%t", got, enabled)
		}
	}
}

func TestRuleValidation(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exit := f.createExit(c, "osaka", ssLink)
	for _, tc := range []struct {
		body  map[string]any
		field string
	}{
		{map[string]any{"action": "block"}, "match"},
		{map[string]any{"domains": []string{"  "}, "action": "block"}, "match"},
		{map[string]any{"domains": []string{"ext:my.dat:ads"}, "action": "block"}, "domains"},
		{map[string]any{"domains": []string{"keyword:google"}, "action": "block"}, "domains"},
		{map[string]any{"domains": []string{"regexp:("}, "action": "block"}, "domains"},
		{map[string]any{"domains": []string{"regexp:"}, "action": "block"}, "domains"},
		{map[string]any{"domains": []string{"bad domain.com"}, "action": "block"}, "domains"},
		{map[string]any{"domains": []string{"geosite:"}, "action": "block"}, "domains"},
		{map[string]any{"ips": []string{"geoip:"}, "action": "block"}, "ips"},
		{map[string]any{"ips": []string{"300.1.1.1"}, "action": "block"}, "ips"},
		{map[string]any{"ips": []string{"example.com"}, "action": "block"}, "ips"},
		{map[string]any{"sources": []string{"geoip:cn"}, "action": "block"}, "sources"},
		{map[string]any{"network": "icmp", "action": "block"}, "network"},
		{map[string]any{"protocols": []string{"ssh"}, "action": "block"}, "protocols"},
		{map[string]any{"clientIds": []int64{}, "action": "block"}, "clientIds"},
		{map[string]any{"clientIds": []int64{99}, "action": "block"}, "clientIds"},
		{map[string]any{"lineIds": []int64{99}, "action": "block"}, "lineIds"},
		{map[string]any{"network": "udp", "action": "exit"}, "exitId"},
		{map[string]any{"network": "udp", "action": "exit", "exitId": exit.ID + 1}, "exitId"},
		{map[string]any{"network": "udp", "action": "allow"}, "action"},
		{map[string]any{"network": "udp"}, "action"},
		{map[string]any{"name": "a\x00b", "network": "udp", "action": "block"}, "name"},
	} {
		w := f.do("POST", "/api/rules", tc.body, withCookie(c))
		if w.Code != http.StatusBadRequest {
			t.Errorf("%v: status %d, want 400 (%s)", tc.body, w.Code, w.Body)
			continue
		}
		expectError(t, w, http.StatusBadRequest, codeInvalid, tc.field)
	}
	many := make([]string, maxRuleEntries+1)
	for i := range many {
		many[i] = fmt.Sprintf("domain:s%d.example.com", i)
	}
	expectError(t, f.do("POST", "/api/rules", map[string]any{"domains": many, "action": "block"}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "domains")
	if rules, _ := f.st.ListRules(t.Context()); len(rules) != 0 {
		t.Fatalf("a refused rule was stored: %+v", rules)
	}
}

func TestRuleUpdateOrderAndDelete(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	r1 := f.createRule(c, map[string]any{"name": "one", "network": "udp", "action": "block"})
	r2 := f.createRule(c, map[string]any{"name": "two", "protocols": []string{"bittorrent"}, "action": "block"})
	r3 := f.createRule(c, map[string]any{"domains": []string{"example.com"}, "action": "direct"})

	// Enabled left out keeps it; false switches the rule off.
	w := f.do("PUT", fmt.Sprintf("/api/rules/%d", r1.ID), map[string]any{"name": "one", "network": "tcp", "action": "direct"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[ruleDTO](t, w); !got.Enabled || got.Network != "tcp" || got.Action != model.RuleDirect || !got.CreatedAt.Equal(r1.CreatedAt) {
		t.Fatalf("updated = %+v", got)
	}
	w = f.do("PUT", fmt.Sprintf("/api/rules/%d", r1.ID), map[string]any{"name": "one", "enabled": false, "network": "tcp", "action": "direct"}, withCookie(c))
	if got := decodeBody[ruleDTO](t, w); got.Enabled {
		t.Fatal("enabled: false left the rule on")
	}
	if e := f.lastAudit(); e.Action != "rule.update" || e.Target != "one" || !strings.HasSuffix(e.Detail, "(off)") {
		t.Errorf("audit = %+v", e)
	}
	expectError(t, f.do("PUT", "/api/rules/99", map[string]any{"network": "udp", "action": "block"}, withCookie(c)), http.StatusNotFound, codeNotFound, "")

	w = f.do("PUT", "/api/rules/order", map[string]any{"ids": []int64{r3.ID, r1.ID, r2.ID}}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := ruleIDList(decodeBody[rulesDTO](t, w).Rules); !reflect.DeepEqual(got, []int64{r3.ID, r1.ID, r2.ID}) {
		t.Fatalf("order = %v", got)
	}
	if e := f.lastAudit(); e.Action != "rule.reorder" || e.Detail != fmt.Sprintf("#%d, one, two", r3.ID) {
		t.Errorf("audit = %+v", e)
	}
	for _, bad := range [][]int64{{r1.ID, r2.ID}, {r1.ID, r1.ID, r2.ID}, {r1.ID, r2.ID, r3.ID, 99}, nil} {
		expectError(t, f.do("PUT", "/api/rules/order", map[string]any{"ids": bad}, withCookie(c)), http.StatusBadRequest, codeInvalid, "ids")
	}
	// The same order again changes nothing and logs nothing.
	syncs := f.eng.syncCount()
	expectStatus(t, f.do("PUT", "/api/rules/order", map[string]any{"ids": []int64{r3.ID, r1.ID, r2.ID}}, withCookie(c)), http.StatusOK)
	if f.eng.syncCount() != syncs || f.lastAudit().Action != "rule.reorder" {
		t.Error("an unchanged order was applied again")
	}

	expectStatus(t, f.do("DELETE", fmt.Sprintf("/api/rules/%d", r1.ID), nil, withCookie(c)), http.StatusNoContent)
	expectError(t, f.do("DELETE", fmt.Sprintf("/api/rules/%d", r1.ID), nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	if got := ruleIDList(decodeBody[rulesDTO](t, f.do("GET", "/api/rules", nil, withCookie(c))).Rules); !reflect.DeepEqual(got, []int64{r3.ID, r2.ID}) {
		t.Fatalf("after delete = %v", got)
	}
	if e := f.lastAudit(); e.Action != "rule.delete" || e.Target != "one" {
		t.Errorf("audit = %+v", e)
	}
}

func TestFallbackExit(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exit := f.createExit(c, "osaka", ssLink)

	w := f.do("PUT", "/api/rules/fallback", map[string]any{"exitId": exit.ID}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[rulesDTO](t, w); got.FallbackExitID == nil || *got.FallbackExitID != exit.ID {
		t.Fatalf("fallback = %v", got.FallbackExitID)
	}
	if e := f.lastAudit(); e.Action != "rule.fallback" || e.Detail != "exit osaka" {
		t.Errorf("audit = %+v", e)
	}
	expectError(t, f.do("PUT", "/api/rules/fallback", map[string]any{"exitId": exit.ID + 1}, withCookie(c)), http.StatusBadRequest, codeInvalid, "exitId")
	if id, _ := f.st.FallbackExit(t.Context()); id != exit.ID {
		t.Fatalf("a refused fallback replaced the stored one: %d", id)
	}
	w = f.do("PUT", "/api/rules/fallback", map[string]any{"exitId": nil}, withCookie(c))
	if got := decodeBody[rulesDTO](t, w); got.FallbackExitID != nil {
		t.Fatalf("fallback after null = %v", *got.FallbackExitID)
	}
	if e := f.lastAudit(); e.Detail != "internet" {
		t.Errorf("audit = %+v", e)
	}
}

func TestClientExit(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exit := f.createExit(c, "osaka", ssLink)

	w := f.do("POST", "/api/clients", map[string]any{"name": "phone", "exitId": exit.ID}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	phone := decodeBody[clientDTO](t, w)
	if phone.ExitID == nil || *phone.ExitID != exit.ID {
		t.Fatalf("created visitor exit = %v", phone.ExitID)
	}
	expectError(t, f.do("POST", "/api/clients", map[string]any{"name": "tablet", "exitId": exit.ID + 1}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "exitId")

	// PUT replaces the visitor: exitId left out goes back to the line's exit.
	w = f.do("PUT", fmt.Sprintf("/api/clients/%d", phone.ID), map[string]any{"name": "phone"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[clientDTO](t, w); got.ExitID != nil {
		t.Fatalf("exit after PUT without exitId = %v", *got.ExitID)
	}
	if e := f.lastAudit(); e.Action != "client.update" || e.Detail != "exit → the line's" {
		t.Errorf("audit = %+v", e)
	}
	w = f.do("PUT", fmt.Sprintf("/api/clients/%d", phone.ID), map[string]any{"name": "phone", "exitId": exit.ID}, withCookie(c))
	if got := decodeBody[clientDTO](t, w); got.ExitID == nil || *got.ExitID != exit.ID {
		t.Fatalf("exit after setting it = %v", got.ExitID)
	}
	if e := f.lastAudit(); e.Detail != "exit → osaka" {
		t.Errorf("audit = %+v", e)
	}
	list := decodeBody[map[string][]clientDTO](t, f.do("GET", "/api/clients", nil, withCookie(c)))
	if got := list["clients"][0].ExitID; got == nil || *got != exit.ID {
		t.Fatalf("listed exit = %v", got)
	}
}

// An exit Xray refuses must not stay wired in: at the next start Xray would refuse to run
// any line. Whatever pointed at it goes back to what it was.
func TestRulesAndExitsXrayRefusesAreRolledBack(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exit := f.createExit(c, "osaka", ssLink)
	phone := f.createClient(c, "phone", 0)
	rule := f.createRule(c, map[string]any{"name": "udp", "network": "udp", "action": "block"})

	usesExit := func(ctx context.Context) (string, bool) {
		rules, _ := f.st.ListRules(ctx)
		for _, r := range rules {
			if r.ExitID == exit.ID {
				return "bad exit", true
			}
		}
		clients, _ := f.st.ListClients(ctx)
		for _, cl := range clients {
			if cl.ExitID == exit.ID {
				return "bad exit", true
			}
		}
		fb, _ := f.st.FallbackExit(ctx)
		return "bad exit", fb == exit.ID
	}
	f.eng.refuseWhen(usesExit)

	expectError(t, f.do("POST", "/api/rules", map[string]any{"network": "tcp", "action": "exit", "exitId": exit.ID}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "rule")
	expectError(t, f.do("PUT", fmt.Sprintf("/api/rules/%d", rule.ID), map[string]any{"network": "tcp", "action": "exit", "exitId": exit.ID}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "rule")
	rules, _ := f.st.ListRules(t.Context())
	if len(rules) != 1 || rules[0].Network != "udp" || rules[0].Action != model.RuleBlock || rules[0].Name != "udp" {
		t.Fatalf("rules after refusals = %+v", rules)
	}

	expectError(t, f.do("PUT", "/api/rules/fallback", map[string]any{"exitId": exit.ID}, withCookie(c)), http.StatusBadRequest, codeInvalid, "exitId")
	if id, _ := f.st.FallbackExit(t.Context()); id != 0 {
		t.Fatalf("refused fallback stayed: %d", id)
	}

	expectError(t, f.do("PUT", fmt.Sprintf("/api/clients/%d", phone.ID), map[string]any{"name": "renamed", "exitId": exit.ID}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "exitId")
	if got, _ := f.st.GetClient(t.Context(), phone.ID); got.ExitID != 0 || got.Name != "phone" {
		t.Fatalf("refused visitor change stayed: %+v", got)
	}
	expectError(t, f.do("POST", "/api/clients", map[string]any{"name": "tablet", "exitId": exit.ID}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "exitId")
	if clients, _ := f.st.ListClients(t.Context()); len(clients) != 1 {
		t.Fatalf("refused visitor was kept: %+v", clients)
	}
}

func TestDeletingAnExitNamesAndUnhooksVisitorsRulesAndFallback(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	exit := f.createExit(c, "osaka", ssLink)
	w := f.do("POST", "/api/clients", map[string]any{"name": "phone", "exitId": exit.ID}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	phone := decodeBody[clientDTO](t, w)
	rule := f.createRule(c, map[string]any{"name": "ai", "domains": []string{"geosite:openai"}, "action": "exit", "exitId": exit.ID})
	expectStatus(t, f.do("PUT", "/api/rules/fallback", map[string]any{"exitId": exit.ID}, withCookie(c)), http.StatusOK)

	w = f.do("DELETE", fmt.Sprintf("/api/exits/%d", exit.ID), nil, withCookie(c))
	expectError(t, w, http.StatusConflict, codeConflict, "exit")
	if body := w.Body.String(); !strings.Contains(body, "visitor phone") || !strings.Contains(body, "rule ai") || !strings.Contains(body, "the fallback") {
		t.Fatalf("conflict = %s", body)
	}
	expectStatus(t, f.do("DELETE", fmt.Sprintf("/api/exits/%d?unlink=1", exit.ID), nil, withCookie(c)), http.StatusNoContent)

	if got, _ := f.st.GetClient(t.Context(), phone.ID); got.ExitID != 0 {
		t.Errorf("visitor still points at the deleted exit: %d", got.ExitID)
	}
	// The rule is switched off, not left to send its traffic straight out.
	if got, _ := f.st.GetRule(t.Context(), rule.ID); got.Enabled || got.ExitID != 0 {
		t.Errorf("rule after its exit went = %+v", got)
	}
	if id, _ := f.st.FallbackExit(t.Context()); id != 0 {
		t.Errorf("fallback still points at the deleted exit: %d", id)
	}
}
