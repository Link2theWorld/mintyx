package panel

import (
	"context"
	"errors"
	"net/http"
	"net/netip"
	"net/url"
	"slices"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// trafficDTO is the traffic policy every line follows: what is blocked and how the server reaches
// out. GET answers with the stored policy, or the default one until it is first saved.
type trafficDTO struct {
	BlockChina      bool     `json:"blockChina"`
	BlockBitTorrent bool     `json:"blockBitTorrent"`
	BlockIPv6       bool     `json:"blockIPv6"`
	IPv4Only        bool     `json:"ipv4Only"`
	DNSServers      []string `json:"dnsServers"`
	// DefaultDNSServers is what the settings page offers to go back to; PUT ignores it.
	DefaultDNSServers []string `json:"defaultDnsServers"`
}

const maxDNSServers = 8

// dnsSchemes are the Xray DNS address forms that carry a host; "localhost" and a bare IP
// address are taken too.
var dnsSchemes = map[string]bool{"https": true, "https+local": true, "tcp": true, "tcp+local": true, "quic+local": true}

func trafficToDTO(p model.TrafficPolicy) trafficDTO {
	servers := p.DNSServers
	if servers == nil {
		servers = []string{}
	}
	return trafficDTO{
		BlockChina: p.BlockChina, BlockBitTorrent: p.BlockBitTorrent, BlockIPv6: p.BlockIPv6,
		IPv4Only: p.IPv4Only, DNSServers: servers, DefaultDNSServers: model.DefaultDNSServers(),
	}
}

func validDNSServer(v string) bool {
	if v == "localhost" {
		return true
	}
	if _, err := netip.ParseAddr(v); err == nil {
		return true
	}
	u, err := url.Parse(v)
	return err == nil && dnsSchemes[u.Scheme] && u.Host != "" && u.User == nil &&
		u.RawQuery == "" && u.Fragment == "" && !u.ForceQuery && validDialHost(u.Hostname())
}

func trafficFromDTO(d trafficDTO) (model.TrafficPolicy, error) {
	p := model.TrafficPolicy{
		BlockChina: d.BlockChina, BlockBitTorrent: d.BlockBitTorrent, BlockIPv6: d.BlockIPv6,
		IPv4Only: d.IPv4Only, DNSServers: []string{},
	}
	for _, s := range d.DNSServers {
		s = strings.TrimSpace(s)
		if s == "" {
			continue
		}
		if !validDNSServer(s) {
			return p, invalid("dnsServers", "each DNS server must be an IP address, localhost, or a URL such as https+local://1.1.1.1/dns-query")
		}
		if slices.Contains(p.DNSServers, s) {
			return p, invalid("dnsServers", "a DNS server is listed twice")
		}
		p.DNSServers = append(p.DNSServers, s)
	}
	if len(p.DNSServers) > maxDNSServers {
		return p, invalid("dnsServers", "at most 8 DNS servers")
	}
	if p.IPv4Only && len(p.DNSServers) == 0 {
		return p, invalid("dnsServers", "IPv4 only needs at least one DNS server")
	}
	return p, nil
}

func (s *Server) getTraffic(w http.ResponseWriter, r *http.Request) {
	p, err := s.st.TrafficPolicy(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, trafficToDTO(p))
}

func (s *Server) putTraffic(w http.ResponseWriter, r *http.Request) {
	var in trafficDTO
	if !decodeJSON(w, r, &in) {
		return
	}
	p, err := trafficFromDTO(in)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	prev, err := s.st.TrafficPolicy(ctx)
	if err == nil {
		err = s.st.SetTrafficPolicy(ctx, p)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	syncErr := s.syncLocked(ctx)
	if errors.Is(syncErr, ErrConfigRejected) {
		// Most likely the geo files the China block needs are missing.
		undone, err := s.undoRefused(ctx, wasRefused,
			func(ctx context.Context) error { return s.st.SetTrafficPolicy(ctx, prev) },
			func(ctx context.Context) error { return s.st.SetTrafficPolicy(ctx, p) })
		if err != nil {
			s.writeFail(w, errors.Join(syncErr, err))
			return
		}
		if undone {
			s.writeFail(w, invalid("traffic", "Xray refused this policy, so it was not saved: "+syncErr.Error()))
			return
		}
	}
	s.audit(r, "settings.traffic", "traffic", trafficChanges(prev, p))
	respondSynced(w, syncErr, http.StatusOK, trafficToDTO(p))
}

// trafficChanges lists what a save changed, for the audit log.
func trafficChanges(prev, next model.TrafficPolicy) string {
	onOff := func(b bool) string {
		if b {
			return "on"
		}
		return "off"
	}
	var out []string
	for _, f := range []struct {
		name       string
		prev, next bool
	}{
		{"blockChina", prev.BlockChina, next.BlockChina},
		{"blockBitTorrent", prev.BlockBitTorrent, next.BlockBitTorrent},
		{"blockIPv6", prev.BlockIPv6, next.BlockIPv6},
		{"ipv4Only", prev.IPv4Only, next.IPv4Only},
	} {
		if f.prev != f.next {
			out = append(out, f.name+"="+onOff(f.next))
		}
	}
	if !slices.Equal(prev.DNSServers, next.DNSServers) {
		out = append(out, "dnsServers="+strings.Join(next.DNSServers, " "))
	}
	return strings.Join(out, ", ")
}
