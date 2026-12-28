package core

//go:generate bash ../tool/update_china_geodata.sh

import (
	"bytes"
	_ "embed"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net/netip"
	"slices"
	"strings"
	"sync"

	"github.com/klauspost/compress/zstd"
	"github.com/metacubex/mihomo/component/cidr"
	"github.com/metacubex/mihomo/component/trie"
	"github.com/metacubex/mihomo/component/wildcard"
	C "github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	rp "github.com/metacubex/mihomo/rules/provider"
	RW "github.com/metacubex/mihomo/rules/wrapper"
)

//go:embed geodata/cn_domain.mrs
var embeddedChinaDomainMRS []byte

//go:embed geodata/cn_ip.mrs
var embeddedChinaIPMRS []byte

type chinaGeodata struct {
	domains  *trie.DomainSet
	cnIPs    *cidr.IpCidrSet
	as132203 *cidr.IpCidrSet
}

var (
	chinaGeoOnce sync.Once
	chinaGeo     *chinaGeodata
	chinaGeoErr  error
)

func loadChinaGeodata() (*chinaGeodata, error) {
	chinaGeoOnce.Do(func() {
		domains, err := decodeDomainMRS(embeddedChinaDomainMRS)
		if err != nil {
			chinaGeoErr = fmt.Errorf("decode embedded cn_domain.mrs: %w", err)
			return
		}
		cnIPs, err := decodeIPMRS(embeddedChinaIPMRS)
		if err != nil {
			chinaGeoErr = fmt.Errorf("decode embedded cn_ip.mrs: %w", err)
			return
		}
		as132203, err := buildAS132203Set()
		if err != nil {
			chinaGeoErr = fmt.Errorf("build AS132203 set: %w", err)
			return
		}
		chinaGeo = &chinaGeodata{
			domains:  domains,
			cnIPs:    cnIPs,
			as132203: as132203,
		}
	})
	return chinaGeo, chinaGeoErr
}

func openMRSReader(buf []byte, want cp.RuleBehavior) (*zstd.Decoder, error) {
	reader, err := zstd.NewReader(bytes.NewReader(buf))
	if err != nil {
		return nil, err
	}
	var magic [4]byte
	if _, err := io.ReadFull(reader, magic[:]); err != nil {
		reader.Close()
		return nil, err
	}
	if magic != rp.MrsMagicBytes {
		reader.Close()
		return nil, errors.New("invalid MRS magic")
	}
	var behavior [1]byte
	if _, err := io.ReadFull(reader, behavior[:]); err != nil {
		reader.Close()
		return nil, err
	}
	if behavior[0] != want.Byte() {
		reader.Close()
		return nil, fmt.Errorf("unexpected MRS behavior %d", behavior[0])
	}
	var count int64
	if err := binary.Read(reader, binary.BigEndian, &count); err != nil {
		reader.Close()
		return nil, err
	}
	var extraLen int64
	if err := binary.Read(reader, binary.BigEndian, &extraLen); err != nil {
		reader.Close()
		return nil, err
	}
	if extraLen < 0 {
		reader.Close()
		return nil, errors.New("negative MRS extra length")
	}
	if extraLen > 0 {
		if _, err := io.CopyN(io.Discard, reader, extraLen); err != nil {
			reader.Close()
			return nil, err
		}
	}
	return reader, nil
}

func decodeDomainMRS(buf []byte) (*trie.DomainSet, error) {
	reader, err := openMRSReader(buf, cp.Domain)
	if err != nil {
		return nil, err
	}
	defer reader.Close()
	return trie.ReadDomainSetBin(reader)
}

func decodeIPMRS(buf []byte) (*cidr.IpCidrSet, error) {
	reader, err := openMRSReader(buf, cp.IPCIDR)
	if err != nil {
		return nil, err
	}
	defer reader.Close()
	return cidr.ReadIpCidrSet(reader)
}

func buildAS132203Set() (*cidr.IpCidrSet, error) {
	set := cidr.NewIpCidrSet()
	for _, prefix := range as132203Prefixes {
		if err := set.AddIpCidrForString(prefix); err != nil {
			return nil, err
		}
	}
	if err := set.Merge(); err != nil {
		return nil, err
	}
	return set, nil
}

var browserProcesses = []string{
	"*browser*",
	"*chrome*",
	"*chromium*",
	"*firefox*",
	"*msedge*",
	"*safari*",
	"*vivaldi*",
	"360se*",
	"2345explorer*",
	"arc",
	"arc helper*",
	"arc.exe",
	"brave*",
	"chatgpt atlas*",
	"com.apple.webkit*",
	"com.duckduckgo*",
	"com.microsoft.emmx*",
	"com.opera*",
	"com.tencent.mtt*",
	"com.ucmobile*",
	"comet*",
	"dia",
	"dia helper*",
	"dia.exe",
	"duckduckgo*",
	"iexplore*",
	"librewolf*",
	"liebao*",
	"mark.via*",
	"maxthon*",
	"microsoft edge*",
	"opera*",
	"orion*",
	"plugin-container*",
	"quark",
	"quark helper*",
	"quark.exe",
	"sogouexplorer*",
	"thorium*",
	"waterfox*",
	"zen*",
}

func isBrowser(metadata *C.Metadata, helper C.RuleMatchHelper) bool {
	if helper.FindProcess != nil {
		helper.FindProcess()
	}
	process := strings.ToLower(metadata.Process)
	return slices.ContainsFunc(browserProcesses, func(pattern string) bool {
		return wildcard.Match(pattern, process)
	})
}

// WebRTC shows a page the address its UDP leaves from, so a browser's never goes direct. QUIC is refused rather than
// carried: the browser then loads the site over TCP, which does go direct.
func chinaAdapter(metadata *C.Metadata, helper C.RuleMatchHelper) string {
	switch {
	case metadata.NetWork != C.UDP || !isBrowser(metadata, helper):
		return "DIRECT"
	case metadata.DstPort == 443:
		return "REJECT"
	default:
		return udpCarrierName
	}
}

type embeddedDomainRule struct {
	ruleType C.RuleType
	payload  string
	adapter  string
	set      *trie.DomainSet
}

func (r *embeddedDomainRule) RuleType() C.RuleType    { return r.ruleType }
func (r *embeddedDomainRule) Adapter() string         { return r.adapter }
func (r *embeddedDomainRule) Payload() string         { return r.payload }
func (r *embeddedDomainRule) ProviderNames() []string { return nil }

func (r *embeddedDomainRule) MatchDomain(domain string) bool {
	return len(domain) > 0 && r.set != nil && r.set.Has(domain)
}

func (r *embeddedDomainRule) Match(metadata *C.Metadata, helper C.RuleMatchHelper) (bool, string) {
	if r.MatchDomain(metadata.RuleHost()) {
		return true, chinaAdapter(metadata, helper)
	}
	return false, ""
}

type embeddedIPRule struct {
	ruleType C.RuleType
	payload  string
	adapter  string
	set      *cidr.IpCidrSet
}

func (r *embeddedIPRule) RuleType() C.RuleType    { return r.ruleType }
func (r *embeddedIPRule) Adapter() string         { return r.adapter }
func (r *embeddedIPRule) Payload() string         { return r.payload }
func (r *embeddedIPRule) ProviderNames() []string { return nil }

func (r *embeddedIPRule) MatchIp(ip netip.Addr) bool {
	return ip.IsValid() && r.set != nil && r.set.IsContain(ip.Unmap())
}

func (r *embeddedIPRule) Match(metadata *C.Metadata, helper C.RuleMatchHelper) (bool, string) {
	if r.MatchIp(metadata.DstIP) {
		return true, chinaAdapter(metadata, helper)
	}
	return false, ""
}

func chinaDirectRules() ([]C.Rule, error) {
	data, err := loadChinaGeodata()
	if err != nil {
		return nil, err
	}
	return []C.Rule{
		RW.NewRuleWrapper(&embeddedDomainRule{
			ruleType: C.GEOSITE,
			payload:  "cn",
			adapter:  "DIRECT",
			set:      data.domains,
		}),
		RW.NewRuleWrapper(&embeddedIPRule{
			ruleType: C.GEOIP,
			payload:  "CN",
			adapter:  "DIRECT",
			set:      data.cnIPs,
		}),
		RW.NewRuleWrapper(&embeddedIPRule{
			ruleType: C.IPCIDR,
			payload:  "AS132203",
			adapter:  "DIRECT",
			set:      data.as132203,
		}),
	}, nil
}
