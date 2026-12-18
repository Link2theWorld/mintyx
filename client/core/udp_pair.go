package core

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"net"
	"slices"
	"strings"
	"unicode"

	"github.com/metacubex/mihomo/adapter/outbound"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

// The UDP the selected server cannot carry itself leaves through another node
// on the same server, so both share one exit IP; with none, UDP is refused.
const (
	udpCarrierName = "Myntra UDP"
	udpCarrierType = "myntra-udp"
)

var (
	errUDPOnly      = errors.New("myntra udp carries UDP only")
	errNoSelection  = errors.New("no server is selected")
	udpCarrierRanks = map[C.AdapterType]int{C.Hysteria2: 0, C.Tuic: 1, C.Hysteria: 2}
	notCarriers     = []C.AdapterType{
		C.Direct, C.Reject, C.RejectDrop, C.Compatible, C.Pass, C.Dns, C.Rematch,
		C.Relay, C.Selector, C.Fallback, C.URLTest, C.LoadBalance, C.Pair,
	}
)

type udpCarrier struct {
	*outbound.Base
}

func init() {
	outbound.RegisterExternal(udpCarrierType, func(map[string]any, outbound.BasicOption) (outbound.ProxyAdapter, error) {
		return &udpCarrier{Base: outbound.NewBase(outbound.BaseOption{
			Name: udpCarrierName,
			Type: C.Pair,
			UDP:  true,
		})}, nil
	})
}

func (u *udpCarrier) DialContext(context.Context, *C.Metadata) (C.Conn, error) {
	return nil, errUDPOnly
}

func (u *udpCarrier) ListenPacketContext(ctx context.Context, metadata *C.Metadata) (C.PacketConn, error) {
	carrier, err := currentUDPCarrier()
	if err != nil {
		return nil, err
	}
	pc, err := carrier.ListenPacketContext(ctx, metadata)
	if err != nil {
		return nil, err
	}
	pc.AppendToChains(u)
	return pc, nil
}

func currentUDPCarrier() (C.Proxy, error) {
	proxies := tunnel.Proxies()
	group, ok := proxies[lockdownGroup]
	if !ok {
		return nil, errNoSelection
	}
	selector, ok := group.Adapter().(interface {
		Now() string
		Proxies() []C.Proxy
	})
	if !ok {
		return nil, errNoSelection
	}
	members := selector.Proxies()
	var selected C.Proxy
	for _, member := range members {
		if member.Name() == selector.Now() {
			selected = member
		}
	}
	candidates := members
	for _, proxy := range proxies {
		candidates = append(candidates, proxy)
	}
	return pairUDP(selected, candidates)
}

func pairUDP(selected C.Proxy, candidates []C.Proxy) (C.Proxy, error) {
	if selected == nil || slices.Contains(notCarriers, selected.Type()) {
		return nil, errNoSelection
	}
	if selected.SupportUDP() {
		return selected, nil
	}
	host := serverHost(selected.Addr())
	words := nodeWordsOf(selected.Name())
	var best C.Proxy
	var bestAffinity nameAffinity
	for _, candidate := range candidates {
		if !candidate.SupportUDP() || slices.Contains(notCarriers, candidate.Type()) ||
			serverHost(candidate.Addr()) != host {
			continue
		}
		affinity := affinityTo(words, candidate.Name())
		if best == nil || closerCarrier(candidate, affinity, best, bestAffinity) {
			best, bestAffinity = candidate, affinity
		}
	}
	if best == nil {
		return nil, fmt.Errorf("no UDP node such as hy2 shares the server %s", host)
	}
	return best, nil
}

// A server's lines leave through exits of their own and differ only in name,
// so the line's word, the one with a digit, counts before the place words.
func closerCarrier(candidate C.Proxy, affinity nameAffinity, best C.Proxy, bestAffinity nameAffinity) bool {
	if order := affinity.compare(bestAffinity); order != 0 {
		return order > 0
	}
	if rankCarrier(candidate) != rankCarrier(best) {
		return rankCarrier(candidate) < rankCarrier(best)
	}
	return candidate.Name() < best.Name()
}

type wordOverlap struct{ shared, union int }

func (a wordOverlap) compare(b wordOverlap) int {
	return cmp.Compare(a.shared*b.union, b.shared*a.union)
}

func overlapOf(words, other map[string]bool) wordOverlap {
	shared := 0
	for word := range other {
		if words[word] {
			shared++
		}
	}
	return wordOverlap{shared: shared, union: max(len(words)+len(other)-shared, 1)}
}

type nameAffinity struct{ line, rest wordOverlap }

func (a nameAffinity) compare(b nameAffinity) int {
	if order := a.line.compare(b.line); order != 0 {
		return order
	}
	return a.rest.compare(b.rest)
}

type nodeWords struct{ line, rest map[string]bool }

func affinityTo(words nodeWords, name string) nameAffinity {
	other := nodeWordsOf(name)
	return nameAffinity{
		line: overlapOf(words.line, other.line),
		rest: overlapOf(words.rest, other.rest),
	}
}

var protocolWords = map[string]bool{
	"naive": true, "http": true, "https": true, "socks": true, "socks5": true,
	"ss": true, "ssr": true, "shadowsocks": true, "vmess": true, "vless": true,
	"trojan": true, "tuic": true, "hysteria": true, "hysteria2": true, "hy2": true,
	"reality": true, "anytls": true, "wireguard": true, "wg": true,
}

func isRateWord(word string) bool {
	if len(word) < 2 {
		return false
	}
	digits := ""
	switch {
	case word[0] == 'x':
		digits = word[1:]
	case word[len(word)-1] == 'x':
		digits = word[:len(word)-1]
	default:
		return false
	}
	for i := 0; i < len(digits); i++ {
		if digits[i] < '0' || digits[i] > '9' {
			return false
		}
	}
	return true
}

func nodeWordsOf(name string) nodeWords {
	words := nodeWords{line: map[string]bool{}, rest: map[string]bool{}}
	for _, word := range strings.FieldsFunc(strings.ToLower(name), func(r rune) bool {
		return !unicode.IsLetter(r) && !unicode.IsDigit(r)
	}) {
		switch {
		case protocolWords[word] || isRateWord(word):
		case strings.ContainsFunc(word, unicode.IsDigit):
			words.line[word] = true
		default:
			words.rest[word] = true
		}
	}
	return words
}

func rankCarrier(proxy C.Proxy) int {
	if rank, ok := udpCarrierRanks[proxy.Type()]; ok {
		return rank
	}
	return len(udpCarrierRanks)
}

func serverHost(addr string) string {
	host, _, err := net.SplitHostPort(addr)
	if err != nil {
		host = addr
	}
	return strings.TrimSuffix(strings.ToLower(host), ".")
}

func udpCarrierFor() string {
	carrier, err := currentUDPCarrier()
	if err != nil {
		return ""
	}
	return carrier.Name()
}
