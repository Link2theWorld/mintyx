package panel

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/netip"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// ruleDTO is one row of the rules table. clientIds and lineIds null mean every visitor and
// every line. An empty list means every visitor (line) the rule was limited to has been deleted
// since: the rule matches no one until it is edited.
type ruleDTO struct {
	ID        int64            `json:"id"`
	Name      string           `json:"name"`
	Enabled   bool             `json:"enabled"`
	ClientIDs []int64          `json:"clientIds"`
	LineIDs   []int64          `json:"lineIds"`
	Domains   []string         `json:"domains"`
	IPs       []string         `json:"ips"`
	Network   string           `json:"network"`
	Protocols []string         `json:"protocols"`
	Sources   []string         `json:"sources"`
	Action    model.RuleAction `json:"action"`
	ExitID    *int64           `json:"exitId"`
	CreatedAt time.Time        `json:"createdAt"`
}

// rulesDTO is the rules page: the table in the order it applies, and where traffic that
// nothing claims goes.
type rulesDTO struct {
	Rules []ruleDTO `json:"rules"`
	// FallbackExitID null sends unclaimed traffic straight out of this server.
	FallbackExitID *int64 `json:"fallbackExitId"`
}

// ruleInput creates or replaces a rule. Enabled absent means on for a new rule and unchanged
// for an existing one; exitId is read only when action is exit.
type ruleInput struct {
	Name      string           `json:"name"`
	Enabled   *bool            `json:"enabled"`
	ClientIDs []int64          `json:"clientIds"`
	LineIDs   []int64          `json:"lineIds"`
	Domains   []string         `json:"domains"`
	IPs       []string         `json:"ips"`
	Network   string           `json:"network"`
	Protocols []string         `json:"protocols"`
	Sources   []string         `json:"sources"`
	Action    model.RuleAction `json:"action"`
	ExitID    *int64           `json:"exitId"`
}

// maxRuleEntries caps each list of a rule; a longer list belongs in a geosite or geoip file.
const maxRuleEntries = 1000

// ruleProtocols are the protocols Xray's sniffing names, in the order the page shows them.
var ruleProtocols = []string{"http", "tls", "quic", "bittorrent"}

// geoCode is a geosite or geoip list name, with an optional @attribute for geosite.
var geoCode = regexp.MustCompile(`^[a-z0-9][a-z0-9._!-]*(@[a-z0-9._!-]+)?$`)

func nonNil[T any](v []T) []T {
	if v == nil {
		return []T{}
	}
	return v
}

func ruleToDTO(r model.Rule) ruleDTO {
	return ruleDTO{
		ID: r.ID, Name: r.Name, Enabled: r.Enabled, ClientIDs: r.ClientIDs, LineIDs: r.LineIDs,
		Domains: nonNil(r.Domains), IPs: nonNil(r.IPs), Network: r.Network, Protocols: nonNil(r.Protocols),
		Sources: nonNil(r.Sources), Action: r.Action, ExitID: optionalID(r.ExitID), CreatedAt: r.CreatedAt,
	}
}

// normalizeDomain checks one domain matcher. A bare name is taken as "domain:", the name and
// its subdomains, which is what an admin pasting a site's address means; Xray itself would
// match it as a substring anywhere in the name.
func normalizeDomain(v string) (string, error) {
	kind, value, found := strings.Cut(v, ":")
	if !found {
		kind, value = "domain", v
	}
	kind = strings.ToLower(kind)
	switch kind {
	case "geosite":
		value = strings.ToLower(value)
		if !geoCode.MatchString(value) {
			return "", fmt.Errorf("%q is not a geosite list name", v)
		}
	case "domain", "full":
		value = strings.TrimSuffix(strings.ToLower(value), ".")
		if !validHostname(value) {
			return "", fmt.Errorf("%q is not a domain name", v)
		}
	case "regexp":
		if value == "" {
			return "", fmt.Errorf("%q has an empty regular expression", v)
		}
		if _, err := regexp.Compile(value); err != nil {
			return "", fmt.Errorf("%q: %v", v, err)
		}
	default:
		return "", fmt.Errorf("%q must start with geosite:, domain:, full: or regexp:, or be a plain domain name", v)
	}
	return kind + ":" + value, nil
}

// normalizeAddr checks an IP address or CIDR, and with geo a "geoip:" list, which may be
// negated with "!".
func normalizeAddr(v string, geo bool) (string, error) {
	if code, ok := strings.CutPrefix(strings.ToLower(v), "geoip:"); ok && geo {
		if !geoCode.MatchString(strings.TrimPrefix(code, "!")) || strings.Contains(code, "@") {
			return "", fmt.Errorf("%q is not a geoip list name", v)
		}
		return "geoip:" + code, nil
	}
	if a, err := netip.ParseAddr(v); err == nil && a.Zone() == "" {
		return a.Unmap().String(), nil
	}
	if p, err := netip.ParsePrefix(v); err == nil {
		return p.Masked().String(), nil
	}
	if geo {
		return "", fmt.Errorf("%q is not an IP address, a CIDR or a geoip: list", v)
	}
	return "", fmt.Errorf("%q is not an IP address or a CIDR", v)
}

// ruleList trims, drops blank entries and repeats, and normalizes each entry.
func ruleList(field string, in []string, norm func(string) (string, error)) ([]string, error) {
	out := []string{}
	for _, v := range in {
		v = strings.TrimSpace(v)
		if v == "" {
			continue
		}
		n, err := norm(v)
		if err != nil {
			return nil, invalid(field, err.Error())
		}
		if !slices.Contains(out, n) {
			out = append(out, n)
		}
	}
	if len(out) > maxRuleEntries {
		return nil, invalid(field, fmt.Sprintf("at most %d entries", maxRuleEntries))
	}
	return out, nil
}

func ruleIDs(field, what string, ids []int64) ([]int64, error) {
	if ids == nil {
		return nil, nil
	}
	if len(ids) == 0 {
		return nil, invalid(field, "choose at least one "+what+", or null for every "+what)
	}
	out := slices.Sorted(slices.Values(ids))
	return slices.Compact(out), nil
}

func ruleScopeIDs(field, what string, ids, previous []int64) ([]int64, error) {
	if ids != nil && len(ids) == 0 && previous != nil && len(previous) == 0 {
		return ids, nil
	}
	return ruleIDs(field, what, ids)
}

// rule checks everything about the input that needs no store, and returns the rule to save.
func (in *ruleInput) rule(previous model.Rule) (model.Rule, error) {
	r := model.Rule{Name: strings.TrimSpace(in.Name), Enabled: true, Action: in.Action}
	if r.Name != "" {
		if err := validateName("name", r.Name); err != nil {
			return r, err
		}
	}
	if in.Enabled != nil {
		r.Enabled = *in.Enabled
	}
	var err error
	if r.ClientIDs, err = ruleScopeIDs("clientIds", "visitor", in.ClientIDs, previous.ClientIDs); err != nil {
		return r, err
	}
	if r.LineIDs, err = ruleScopeIDs("lineIds", "line", in.LineIDs, previous.LineIDs); err != nil {
		return r, err
	}
	if r.Domains, err = ruleList("domains", in.Domains, normalizeDomain); err != nil {
		return r, err
	}
	if r.IPs, err = ruleList("ips", in.IPs, func(v string) (string, error) { return normalizeAddr(v, true) }); err != nil {
		return r, err
	}
	if r.Sources, err = ruleList("sources", in.Sources, func(v string) (string, error) { return normalizeAddr(v, false) }); err != nil {
		return r, err
	}
	switch n := strings.ReplaceAll(strings.ToLower(in.Network), " ", ""); n {
	case "", "tcp", "udp", "tcp,udp":
		r.Network = n
	case "udp,tcp":
		r.Network = "tcp,udp"
	default:
		return r, invalid("network", "network must be tcp, udp or tcp,udp")
	}
	for _, p := range in.Protocols {
		p = strings.ToLower(strings.TrimSpace(p))
		if !slices.Contains(ruleProtocols, p) {
			return r, invalid("protocols", fmt.Sprintf("%q is not one of %s", p, strings.Join(ruleProtocols, ", ")))
		}
		if !slices.Contains(r.Protocols, p) {
			r.Protocols = append(r.Protocols, p)
		}
	}
	slices.SortFunc(r.Protocols, func(a, b string) int {
		return slices.Index(ruleProtocols, a) - slices.Index(ruleProtocols, b)
	})
	if r.ClientIDs == nil && r.LineIDs == nil && len(r.Domains) == 0 && len(r.IPs) == 0 && r.Network == "" &&
		len(r.Protocols) == 0 && len(r.Sources) == 0 {
		return r, invalid("match", "a rule needs at least one condition; to send all other traffic somewhere, set the fallback exit")
	}
	switch r.Action {
	case model.RuleDirect, model.RuleBlock:
	case model.RuleExit:
		if r.ExitID = derefID(in.ExitID); r.ExitID == 0 {
			return r, invalid("exitId", "choose the exit this rule sends traffic to")
		}
	default:
		return r, invalid("action", "action must be direct, block or exit")
	}
	return r, nil
}

// checkRuleRefs makes sure the visitors, lines and exit a rule names exist, and that the
// exit's chain can be built.
func (s *Server) checkRuleRefs(ctx context.Context, r model.Rule) error {
	if r.ClientIDs != nil {
		clients, err := s.st.ListClients(ctx)
		if err != nil {
			return err
		}
		for _, id := range r.ClientIDs {
			if !slices.ContainsFunc(clients, func(c model.Client) bool { return c.ID == id }) {
				return invalid("clientIds", fmt.Sprintf("no visitor %d", id))
			}
		}
	}
	if r.LineIDs != nil {
		lines, err := s.st.ListLines(ctx)
		if err != nil {
			return err
		}
		for _, id := range r.LineIDs {
			i := slices.IndexFunc(lines, func(l model.Line) bool { return l.ID == id })
			if i < 0 {
				return invalid("lineIds", fmt.Sprintf("no line %d", id))
			}
			if !lines[i].Protocol.ForVisitors() {
				return invalid("lineIds", fmt.Sprintf("%s is a forward line, which goes straight to its target; rules do not apply to it", lines[i].Name))
			}
		}
	}
	if r.ExitID != 0 {
		return s.checkExitTarget(ctx, "exitId", r.ExitID)
	}
	return nil
}

// checkExitTarget checks that traffic can be sent to exit id: it exists and its chain is sound.
func (s *Server) checkExitTarget(ctx context.Context, field string, id int64) error {
	exits, err := s.st.ListExits(ctx)
	if err != nil {
		return err
	}
	byID := make(map[int64]model.Exit, len(exits))
	for _, e := range exits {
		byID[e.ID] = e
	}
	if _, ok := byID[id]; !ok {
		return invalid(field, "no such exit")
	}
	if _, err := model.ExitChain(byID, id); err != nil {
		return invalid(field, err.Error())
	}
	return nil
}

func (s *Server) loadRules(ctx context.Context) (rulesDTO, error) {
	rules, err := s.st.ListRules(ctx)
	if err != nil {
		return rulesDTO{}, err
	}
	fallback, err := s.st.FallbackExit(ctx)
	if err != nil {
		return rulesDTO{}, err
	}
	out := rulesDTO{Rules: make([]ruleDTO, 0, len(rules)), FallbackExitID: optionalID(fallback)}
	for _, r := range rules {
		out.Rules = append(out.Rules, ruleToDTO(r))
	}
	return out, nil
}

func (s *Server) listRules(w http.ResponseWriter, r *http.Request) {
	d, err := s.loadRules(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, d)
}

// ruleLabel names a rule in the audit log and in messages.
func ruleLabel(r model.Rule) string {
	if r.Name != "" {
		return r.Name
	}
	return "#" + strconv.FormatInt(r.ID, 10)
}

// ruleSummary says what a rule matches and where it sends it, for the audit log.
func (s *Server) ruleSummary(ctx context.Context, r model.Rule) string {
	short := func(v []string) string {
		if len(v) > 3 {
			return strings.Join(v[:3], ",") + fmt.Sprintf(" +%d", len(v)-3)
		}
		return strings.Join(v, ",")
	}
	ids := func(v []int64) []string {
		out := make([]string, len(v))
		for i, id := range v {
			out[i] = strconv.FormatInt(id, 10)
		}
		return out
	}
	var parts []string
	for _, f := range []struct {
		name string
		v    []string
		set  bool
	}{
		{"clients", ids(r.ClientIDs), r.ClientIDs != nil},
		{"lines", ids(r.LineIDs), r.LineIDs != nil},
		{"domains", r.Domains, len(r.Domains) > 0},
		{"ips", r.IPs, len(r.IPs) > 0},
		{"network", []string{r.Network}, r.Network != ""},
		{"protocols", r.Protocols, len(r.Protocols) > 0},
		{"sources", r.Sources, len(r.Sources) > 0},
	} {
		if f.set {
			parts = append(parts, f.name+"="+short(f.v))
		}
	}
	target := string(r.Action)
	if r.Action == model.RuleExit {
		target = "exit " + strconv.FormatInt(r.ExitID, 10)
		if e, err := s.st.GetExit(ctx, r.ExitID); err == nil {
			target = "exit " + e.Name
		}
	}
	out := strings.Join(parts, " ") + " → " + target
	if !r.Enabled {
		out += " (off)"
	}
	return out
}

// syncOrUndo syncs a saved change; when Xray refuses it, undo puts the store back (see
// undoRefused) and the answer is 400 on field. ok is false when the answer was written here.
func (s *Server) syncOrUndo(w http.ResponseWriter, ctx context.Context, wasRefused bool, field, what string,
	undo, redo func(context.Context) error) (syncErr error, ok bool) {
	syncErr = s.syncLocked(ctx)
	if !errors.Is(syncErr, ErrConfigRejected) {
		return syncErr, true
	}
	undone, err := s.undoRefused(ctx, wasRefused, undo, redo)
	if err != nil {
		s.writeFail(w, errors.Join(syncErr, err))
		return nil, false
	}
	if undone {
		s.writeFail(w, invalid(field, "Xray refused "+what+", so nothing was changed: "+syncErr.Error()))
		return nil, false
	}
	return syncErr, true
}

func (s *Server) createRule(w http.ResponseWriter, r *http.Request) {
	var in ruleInput
	if !decodeJSON(w, r, &in) {
		return
	}
	rule, err := in.rule(model.Rule{})
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	if err := s.checkRuleRefs(ctx, rule); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.CreateRule(ctx, &rule); err != nil {
		s.writeFail(w, err)
		return
	}
	syncErr, ok := s.syncOrUndo(w, ctx, wasRefused, "rule", "this rule",
		func(ctx context.Context) error { return s.st.DeleteRule(ctx, rule.ID) },
		func(ctx context.Context) error { return s.st.CreateRule(ctx, &rule) })
	if !ok {
		return
	}
	s.audit(r, "rule.create", ruleLabel(rule), s.ruleSummary(ctx, rule))
	saved, err := s.st.GetRule(ctx, rule.ID)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	respondSynced(w, syncErr, http.StatusCreated, ruleToDTO(saved))
}

func (s *Server) updateRule(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	var in ruleInput
	if !decodeJSON(w, r, &in) {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	prev, err := s.st.GetRule(ctx, id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	rule, err := in.rule(prev)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	rule.ID, rule.CreatedAt = prev.ID, prev.CreatedAt
	if in.Enabled == nil {
		rule.Enabled = prev.Enabled
	}
	if err := s.checkRuleRefs(ctx, rule); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.UpdateRule(ctx, &rule); err != nil {
		s.writeFail(w, err)
		return
	}
	syncErr, ok := s.syncOrUndo(w, ctx, wasRefused, "rule", "this rule",
		func(ctx context.Context) error { return s.st.UpdateRule(ctx, &prev) },
		func(ctx context.Context) error { return s.st.UpdateRule(ctx, &rule) })
	if !ok {
		return
	}
	s.audit(r, "rule.update", ruleLabel(rule), s.ruleSummary(ctx, rule))
	saved, err := s.st.GetRule(ctx, id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	respondSynced(w, syncErr, http.StatusOK, ruleToDTO(saved))
}

func (s *Server) deleteRule(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	rule, err := s.st.GetRule(r.Context(), id)
	if err == nil {
		err = s.st.DeleteRule(r.Context(), id)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "rule.delete", ruleLabel(rule), "")
	s.applyAndRespond(w, r, http.StatusNoContent, nil)
}

type ruleOrderInput struct {
	IDs []int64 `json:"ids"`
}

// putRuleOrder puts the rules in the order given, which must name every rule once.
func (s *Server) putRuleOrder(w http.ResponseWriter, r *http.Request) {
	var in ruleOrderInput
	if !decodeJSON(w, r, &in) {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	rules, err := s.st.ListRules(ctx)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	prev := make([]int64, len(rules))
	byID := make(map[int64]model.Rule, len(rules))
	for i, rule := range rules {
		prev[i] = rule.ID
		byID[rule.ID] = rule
	}
	if err := s.st.SetRuleOrder(ctx, in.IDs); err != nil {
		if errors.Is(err, store.ErrInvalid) {
			err = invalid("ids", "list every rule exactly once")
		}
		s.writeFail(w, err)
		return
	}
	var syncErr error
	if !slices.Equal(prev, in.IDs) {
		var ok bool
		syncErr, ok = s.syncOrUndo(w, ctx, wasRefused, "ids", "this order",
			func(ctx context.Context) error { return s.st.SetRuleOrder(ctx, prev) },
			func(ctx context.Context) error { return s.st.SetRuleOrder(ctx, in.IDs) })
		if !ok {
			return
		}
		labels := make([]string, len(in.IDs))
		for i, id := range in.IDs {
			labels[i] = ruleLabel(byID[id])
		}
		s.audit(r, "rule.reorder", "rules", strings.Join(labels, ", "))
	}
	out, err := s.loadRules(ctx)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	respondSynced(w, syncErr, http.StatusOK, out)
}

type fallbackInput struct {
	// ExitID null sends unclaimed traffic straight out of this server.
	ExitID *int64 `json:"exitId"`
}

// putFallback sets the exit that traffic no rule, visitor or line sends elsewhere leaves through.
func (s *Server) putFallback(w http.ResponseWriter, r *http.Request) {
	var in fallbackInput
	if !decodeJSON(w, r, &in) {
		return
	}
	next := derefID(in.ExitID)
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	if next != 0 {
		if err := s.checkExitTarget(ctx, "exitId", next); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	prev, err := s.st.FallbackExit(ctx)
	if err == nil {
		err = s.st.SetFallbackExit(ctx, next)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	var syncErr error
	if prev != next {
		var ok bool
		syncErr, ok = s.syncOrUndo(w, ctx, wasRefused, "exitId", "this fallback exit",
			func(ctx context.Context) error { return s.st.SetFallbackExit(ctx, prev) },
			func(ctx context.Context) error { return s.st.SetFallbackExit(ctx, next) })
		if !ok {
			return
		}
		target := "internet"
		if e, err := s.st.GetExit(ctx, next); err == nil {
			target = "exit " + e.Name
		}
		s.audit(r, "rule.fallback", "fallback", target)
	}
	out, err := s.loadRules(ctx)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	respondSynced(w, syncErr, http.StatusOK, out)
}
