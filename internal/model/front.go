package model

import (
	"net"
	"strconv"
)

// Fronts returns the REALITY lines whose target is Naive line naiveID, enabled or not, in the
// order lines has them.
func Fronts(lines []Line, naiveID int64) []Line {
	var out []Line
	for _, l := range lines {
		if l.Protocol == VLESSReality && l.Reality != nil && l.Reality.TargetLineID == naiveID && naiveID != 0 {
			out = append(out, l)
		}
	}
	return out
}

// Front is the REALITY line visitors of Naive line naiveID dial: the enabled one with the
// lowest ID among Fronts. ok is false when none is enabled.
func Front(lines []Line, naiveID int64) (front Line, ok bool) {
	for _, l := range Fronts(lines, naiveID) {
		if l.Enabled && (!ok || l.ID < front.ID) {
			front, ok = l, true
		}
	}
	return front, ok
}

// NaiveListen is where Caddy binds Naive line l. A line some REALITY line fronts, enabled or
// not, is reached through that line, so with no address of its own it listens on loopback only.
func NaiveListen(lines []Line, l Line) string {
	if l.Listen == "" && len(Fronts(lines, l.ID)) > 0 {
		return "127.0.0.1"
	}
	return l.Listen
}

// NaiveTarget is the host:port a REALITY line fronting Naive line l hands connections to.
func NaiveTarget(lines []Line, l Line) string {
	host := NaiveListen(lines, l)
	if host == "" {
		host = "127.0.0.1"
	}
	return net.JoinHostPort(host, strconv.Itoa(l.Port))
}
