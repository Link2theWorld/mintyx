package main

import (
	"bytes"
	"encoding/binary"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/klauspost/compress/zstd"
	"github.com/metacubex/mihomo/component/cidr"
	"github.com/metacubex/mihomo/component/geodata"
	"github.com/metacubex/mihomo/component/geodata/router"
	_ "github.com/metacubex/mihomo/component/geodata/standard"
	"github.com/metacubex/mihomo/component/trie"
	cp "github.com/metacubex/mihomo/constant/provider"
	rp "github.com/metacubex/mihomo/rules/provider"
	"github.com/oschwald/maxminddb-golang"
)

func main() {
	geositeDat := flag.String("geosite-dat", "", "path to GEOSITE.dat")
	mmdbPath := flag.String("mmdb", "", "path to GEOIP.metadb")
	domainLists := flag.String("domain-lists", "", "comma-separated paths to domain .list or .mrs files")
	ipList := flag.String("ip-list", "", "path to IP CIDR .list or .mrs file")
	exclude := flag.String("exclude", "", "comma-separated domains the geosite lists as cn by mistake")
	outDir := flag.String("out-dir", "geodata", "output directory for .mrs files")
	flag.Parse()

	domains, err := loadDomains(*geositeDat, *domainLists)
	if err != nil {
		fatalf("load domains: %v", err)
	}
	excluded := strings.FieldsFunc(*exclude, func(r rune) bool { return r == ',' })
	domains = withoutDomains(domains, excluded)
	prefixes, err := loadIPPrefixes(*mmdbPath, *ipList)
	if err != nil {
		fatalf("load ip prefixes: %v", err)
	}

	domainMRS, domainSet, err := buildDomainMRS(domains)
	if err != nil {
		fatalf("build cn_domain.mrs: %v", err)
	}
	if err := verifyDomainSet(domainSet, len(domains), excluded); err != nil {
		fatalf("verify cn_domain.mrs: %v", err)
	}

	ipMRS, ipSet, err := buildIPMRS(prefixes)
	if err != nil {
		fatalf("build cn_ip.mrs: %v", err)
	}
	if err := verifyIPSet(ipSet, len(prefixes)); err != nil {
		fatalf("verify cn_ip.mrs: %v", err)
	}

	if err := os.MkdirAll(*outDir, 0o755); err != nil {
		fatalf("mkdir %s: %v", *outDir, err)
	}
	domainOut := filepath.Join(*outDir, "cn_domain.mrs")
	ipOut := filepath.Join(*outDir, "cn_ip.mrs")
	if err := os.WriteFile(domainOut, domainMRS, 0o644); err != nil {
		fatalf("write %s: %v", domainOut, err)
	}
	if err := os.WriteFile(ipOut, ipMRS, 0o644); err != nil {
		fatalf("write %s: %v", ipOut, err)
	}
	fmt.Printf("wrote %s (%d entries, %d bytes) and %s (%d prefixes, %d bytes)\n",
		domainOut, len(domains), len(domainMRS), ipOut, len(prefixes), len(ipMRS))
}

func fatalf(format string, args ...any) {
	fmt.Fprintf(os.Stderr, format+"\n", args...)
	os.Exit(1)
}

func loadDomains(geositeDat, domainLists string) ([]string, error) {
	if geositeDat != "" && domainLists != "" {
		return nil, errors.New("specify only one of -geosite-dat or -domain-lists")
	}
	if geositeDat != "" {
		return loadDomainsFromDat(geositeDat, "cn", "tencent")
	}
	if domainLists == "" {
		return nil, errors.New("either -geosite-dat or -domain-lists is required")
	}
	var all []string
	for _, rawPath := range strings.Split(domainLists, ",") {
		path := strings.TrimSpace(rawPath)
		if path == "" {
			continue
		}
		entries, err := readRuleLines(path, cp.Domain)
		if err != nil {
			return nil, fmt.Errorf("%s: %w", path, err)
		}
		all = append(all, entries...)
	}
	slices.Sort(all)
	return slices.Compact(all), nil
}

func withoutDomains(entries, excluded []string) []string {
	return slices.DeleteFunc(entries, func(entry string) bool {
		host := strings.TrimPrefix(entry, "+.")
		return slices.ContainsFunc(excluded, func(domain string) bool {
			return host == domain || strings.HasSuffix(host, "."+domain)
		})
	})
}

func loadDomainsFromDat(path string, lists ...string) ([]string, error) {
	buf, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	loader, err := geodata.GetGeoDataLoader("standard")
	if err != nil {
		return nil, err
	}
	var entries []string
	var unrepresented []*router.Domain
	for _, list := range lists {
		domains, err := loader.LoadSiteByBytes(buf, list)
		if err != nil {
			return nil, fmt.Errorf("load %s: %w", list, err)
		}
		for _, d := range domains {
			switch d.Type {
			case router.Domain_Domain:
				entries = append(entries, "+."+strings.ToLower(d.Value))
			case router.Domain_Full:
				entries = append(entries, strings.ToLower(d.Value))
			default:
				unrepresented = append(unrepresented, d)
			}
		}
	}
	slices.Sort(entries)
	entries = slices.Compact(entries)
	if len(unrepresented) > 0 {
		if err := verifyRegexCovered(entries, unrepresented); err != nil {
			return nil, err
		}
	}
	return entries, nil
}

func verifyRegexCovered(entries []string, extra []*router.Domain) error {
	var builder trie.DomainSetBuilder
	for _, entry := range entries {
		if err := builder.Insert(entry); err != nil {
			return err
		}
	}
	set := builder.Build()
	for _, d := range extra {
		if d.Type != router.Domain_Regex {
			return fmt.Errorf("unsupported non-domain geosite rule: %v %q", d.Type, d.Value)
		}
		// Known Tencent COS regional regexes are covered by parent Domain suffixes.
		samples := []string{
			"bucket.ap-beijing.myqcloud.com",
			"bucket.ap-shanghai.tencentcos.cn",
			"bucket.ap-guangzhou.tencentcos.com",
			"bucket.ap-shenzhen.tencentcos.com.cn",
		}
		if !strings.Contains(d.Value, "myqcloud") && !strings.Contains(d.Value, "tencentcos") {
			return fmt.Errorf("uncovered regex rule in geosite: %q", d.Value)
		}
		for _, s := range samples {
			if !set.Has(s) {
				return fmt.Errorf("domain set misses %q for regex %q", s, d.Value)
			}
		}
	}
	return nil
}

func loadIPPrefixes(mmdbPath, ipList string) ([]string, error) {
	if mmdbPath != "" && ipList != "" {
		return nil, errors.New("specify only one of -mmdb or -ip-list")
	}
	if mmdbPath != "" {
		return loadCNPrefixesFromMMDB(mmdbPath)
	}
	if ipList == "" {
		return nil, errors.New("either -mmdb or -ip-list is required")
	}
	entries, err := readRuleLines(ipList, cp.IPCIDR)
	if err != nil {
		return nil, err
	}
	slices.Sort(entries)
	return slices.Compact(entries), nil
}

func loadCNPrefixesFromMMDB(path string) ([]string, error) {
	db, err := maxminddb.Open(path)
	if err != nil {
		return nil, err
	}
	defer db.Close()

	var prefixes []string
	networks := db.Networks(maxminddb.SkipAliasedNetworks)
	for networks.Next() {
		var record any
		subnet, err := networks.Network(&record)
		if err != nil {
			return nil, err
		}
		if !recordHasCN(record) {
			continue
		}
		addr, ok := netip.AddrFromSlice(subnet.IP)
		if !ok {
			continue
		}
		ones, _ := subnet.Mask.Size()
		prefix := netip.PrefixFrom(addr.Unmap(), ones).Masked()
		prefixes = append(prefixes, prefix.String())
	}
	if err := networks.Err(); err != nil {
		return nil, err
	}
	slices.Sort(prefixes)
	return slices.Compact(prefixes), nil
}

func recordHasCN(record any) bool {
	switch v := record.(type) {
	case string:
		return strings.EqualFold(v, "cn")
	case []any:
		for _, item := range v {
			if s, ok := item.(string); ok && strings.EqualFold(s, "cn") {
				return true
			}
		}
	case map[string]any:
		if country, ok := v["country"].(map[string]any); ok {
			if code, ok := country["iso_code"].(string); ok {
				return strings.EqualFold(code, "cn")
			}
		}
	}
	return false
}

var zstdMagic = []byte{0x28, 0xB5, 0x2F, 0xFD}

func readRuleLines(path string, behavior cp.RuleBehavior) ([]string, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if bytes.HasPrefix(raw, zstdMagic) {
		var dumped bytes.Buffer
		if err := rp.ConvertToMrs(raw, behavior, cp.MrsRule, &dumped); err != nil {
			return nil, err
		}
		raw = dumped.Bytes()
	}
	var lines []string
	for _, line := range strings.Split(string(raw), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, "//") {
			continue
		}
		lines = append(lines, line)
	}
	return lines, nil
}

func buildDomainMRS(entries []string) ([]byte, *trie.DomainSet, error) {
	var builder trie.DomainSetBuilder
	count := 0
	for _, entry := range entries {
		if strings.ContainsRune(entry, '/') {
			continue
		}
		if err := builder.Insert(entry); err != nil {
			return nil, nil, fmt.Errorf("insert domain %q: %w", entry, err)
		}
		count++
	}
	set := builder.Build()
	if set == nil || count == 0 {
		return nil, nil, errors.New("empty domain set")
	}
	data, err := encodeMRS(cp.Domain, count, set.WriteBin)
	if err != nil {
		return nil, nil, err
	}
	if err := rp.ConvertToMrs(data, cp.Domain, cp.MrsRule, io.Discard); err != nil {
		return nil, nil, fmt.Errorf("round-trip domain mrs: %w", err)
	}
	return data, set, nil
}

func buildIPMRS(prefixes []string) ([]byte, *cidr.IpCidrSet, error) {
	set := cidr.NewIpCidrSet()
	count := 0
	for _, entry := range prefixes {
		if err := set.AddIpCidrForString(entry); err != nil {
			return nil, nil, fmt.Errorf("insert cidr %q: %w", entry, err)
		}
		count++
	}
	if err := set.Merge(); err != nil {
		return nil, nil, err
	}
	if set.IsEmpty() || count == 0 {
		return nil, nil, errors.New("empty ip set")
	}
	data, err := encodeMRS(cp.IPCIDR, count, set.WriteBin)
	if err != nil {
		return nil, nil, err
	}
	if err := rp.ConvertToMrs(data, cp.IPCIDR, cp.MrsRule, io.Discard); err != nil {
		return nil, nil, fmt.Errorf("round-trip ip mrs: %w", err)
	}
	return data, set, nil
}

func encodeMRS(behavior cp.RuleBehavior, count int, writeBody func(io.Writer) error) ([]byte, error) {
	var out bytes.Buffer
	enc, err := zstd.NewWriter(
		&out,
		zstd.WithEncoderLevel(zstd.SpeedBestCompression),
		zstd.WithEncoderConcurrency(1),
	)
	if err != nil {
		return nil, err
	}
	if _, err := enc.Write(rp.MrsMagicBytes[:]); err != nil {
		_ = enc.Close()
		return nil, err
	}
	if _, err := enc.Write([]byte{behavior.Byte()}); err != nil {
		_ = enc.Close()
		return nil, err
	}
	if err := binary.Write(enc, binary.BigEndian, int64(count)); err != nil {
		_ = enc.Close()
		return nil, err
	}
	if err := binary.Write(enc, binary.BigEndian, int64(0)); err != nil {
		_ = enc.Close()
		return nil, err
	}
	if err := writeBody(enc); err != nil {
		_ = enc.Close()
		return nil, err
	}
	if err := enc.Close(); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}

func verifyDomainSet(set *trie.DomainSet, count int, excluded []string) error {
	if count < 50000 {
		return fmt.Errorf("domain count %d unexpectedly small", count)
	}
	for _, mustMatch := range []string{"baidu.com", "qq.com", "weixin.qq.com", "rumt-sg.com", "taobao.com"} {
		if !set.Has(mustMatch) {
			return fmt.Errorf("domain set missing expected CN/Tencent host %q", mustMatch)
		}
	}
	foreign := []string{"google.com", "github.com", "openai.com", "cloudflare.com", "youtube.com"}
	for _, mustMiss := range slices.Concat(foreign, excluded) {
		if set.Has(mustMiss) {
			return fmt.Errorf("domain set unexpectedly contains non-CN host %q", mustMiss)
		}
	}
	return nil
}

func verifyIPSet(set *cidr.IpCidrSet, count int) error {
	if count < 2000 {
		return fmt.Errorf("ip prefix count %d unexpectedly small", count)
	}
	for _, mustMatch := range []string{"114.114.114.114", "223.5.5.5", "119.29.29.29"} {
		if !set.IsContainForString(mustMatch) {
			return fmt.Errorf("ip set missing expected CN IP %s", mustMatch)
		}
	}
	for _, mustMiss := range []string{"1.1.1.1", "8.8.8.8", "192.0.2.1", "93.184.216.34", "2001:4860:4860::8888"} {
		if set.IsContainForString(mustMiss) {
			return fmt.Errorf("ip set unexpectedly contains non-CN IP %s", mustMiss)
		}
	}
	var v4Addrs uint64
	set.Foreach(func(p netip.Prefix) bool {
		if p.Addr().Is4() {
			v4Addrs += uint64(1) << uint(32-p.Bits())
		}
		return true
	})
	if v4Addrs == 0 || v4Addrs > 500_000_000 {
		return fmt.Errorf("ip set IPv4 coverage %d out of expected range", v4Addrs)
	}
	return nil
}
