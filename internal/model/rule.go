package model

import "time"

// RuleAction is where a rule sends the traffic it matches.
type RuleAction string

const (
	RuleDirect RuleAction = "direct"
	RuleBlock  RuleAction = "block"
	// RuleExit sends it through the exit chain starting at Rule.ExitID.
	RuleExit RuleAction = "exit"
)

func (a RuleAction) Valid() bool {
	switch a {
	case RuleDirect, RuleBlock, RuleExit:
		return true
	}
	return false
}

// Rule sends the traffic it matches somewhere other than where the visitor and the line would
// send it. Rules apply in order, after the traffic policy's blocks and before visitors' and
// lines' own exits. Every condition that is set must hold; a rule sets at least one.
type Rule struct {
	ID int64
	// Name is an optional label for the admin.
	Name    string
	Enabled bool

	// ClientIDs limits the rule to these visitors; nil means every visitor. An empty, non-nil
	// list matches no one: the visitors it named were all deleted.
	ClientIDs []int64
	// LineIDs limits the rule to traffic arriving on these lines, like ClientIDs.
	LineIDs []int64
	// Domains are Xray domain matchers: "geosite:", "domain:", "full:" or "regexp:".
	Domains []string
	// IPs are destination addresses: "geoip:" codes, addresses and CIDRs.
	IPs []string
	// Network is "", "tcp", "udp" or "tcp,udp".
	Network string
	// Protocols are sniffed protocols: http, tls, quic, bittorrent.
	Protocols []string
	// Sources are client addresses and CIDRs, as the server sees them.
	Sources []string

	Action RuleAction
	// ExitID is the first exit of the chain, set exactly when Action is RuleExit.
	ExitID int64

	CreatedAt time.Time
}
