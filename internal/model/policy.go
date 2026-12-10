package model

// TrafficPolicy is what every line blocks and how this server reaches the internet. It applies
// panel-wide. The zero value blocks nothing and leaves Xray's own defaults; a panel uses
// DefaultTrafficPolicy until the admin changes it.
type TrafficPolicy struct {
	// BlockChina drops traffic to mainland China: geosite:cn and geoip:cn. It needs the geo
	// files Xray reads (see the panel's -geo-dir).
	BlockChina bool
	// BlockBitTorrent drops connections Xray sniffs as BitTorrent.
	BlockBitTorrent bool
	// BlockIPv6 drops every IPv6 destination.
	BlockIPv6 bool
	// IPv4Only makes the server, and every exit dialling out of it, resolve names to IPv4 only
	// and reach destinations over IPv4, with DNSServers answering Xray's lookups.
	IPv4Only bool
	// DNSServers are Xray's DNS servers, in Xray's address format, such as
	// "https+local://1.1.1.1/dns-query". Used with IPv4Only.
	DNSServers []string
}

// DefaultDNSServers are DNS over HTTPS at Cloudflare and Google, asked straight from this server.
func DefaultDNSServers() []string {
	return []string{"https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"}
}

// DefaultTrafficPolicy blocks BitTorrent and IPv6 and reaches out over IPv4 only. Mainland China
// stays open, so a client that sends everything here still reaches Chinese sites, and they see
// this server's address rather than the client's.
func DefaultTrafficPolicy() TrafficPolicy {
	return TrafficPolicy{BlockBitTorrent: true, BlockIPv6: true, IPv4Only: true, DNSServers: DefaultDNSServers()}
}
