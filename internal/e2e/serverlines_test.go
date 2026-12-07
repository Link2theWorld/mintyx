package e2e

import (
	"crypto/rand"
	"encoding/base64"
	"net"
	"strconv"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/share"
)

// ssLineAt is a Shadowsocks 2022 line on a port free on both TCP and UDP.
func ssLineAt(t *testing.T, id int64) model.Line {
	t.Helper()
	key := make([]byte, 16)
	_, _ = rand.Read(key)
	return model.Line{ID: id, Name: "ss2022", Protocol: model.Shadowsocks, Port: freeUDPPort(t), Enabled: true,
		Shadowsocks: &model.ShadowsocksParams{Method: model.SS2022AES128, Key: base64.StdEncoding.EncodeToString(key)}}
}

// socksLineAt is a SOCKS5 line on a port free on both TCP and UDP.
func socksLineAt(t *testing.T, id int64) model.Line {
	t.Helper()
	return model.Line{ID: id, Name: "socks5", Protocol: model.SOCKS, Port: freeUDPPort(t), Enabled: true, SOCKS: &model.SOCKSParams{}}
}

// TestShadowsocksLine and TestSOCKSLine run the usual checks against each line, the client being
// an exit made from the visitor's share link, which is how another server uses it.
func TestShadowsocksLine(t *testing.T) {
	good, wrong := clients(engine.NewUUID)
	run(t, scenario{line: ssLineAt(t, 1), good: good, wrong: wrong, startClient: exitBuilderClient(nil)})
}

func TestSOCKSLine(t *testing.T) {
	good, wrong := clients(engine.NewUUID)
	run(t, scenario{line: socksLineAt(t, 1), good: good, wrong: wrong, startClient: exitBuilderClient(nil)})
}

// TestRelayToLandingServerLines is a relay in front of a landing server, both run by the product:
// the relay's REALITY line leaves through an exit made from the landing's Shadowsocks 2022 or
// SOCKS5 share link. A visitor's TCP and UDP must both come out of the landing server, counted
// there under the relay's name. The landing listens on ::1 alone and the relay dials it there, so
// a SOCKS5 UDP ASSOCIATE answered with any other address fails.
func TestRelayToLandingServerLines(t *testing.T) {
	xrayBin(t)
	requireInternet(t)
	for _, tt := range []struct {
		name string
		line func(*testing.T, int64) model.Line
	}{{"shadowsocks 2022", ssLineAt}, {"SOCKS5", socksLineAt}} {
		t.Run(tt.name, func(t *testing.T) {
			relayAccount, _ := clients(engine.NewUUID)
			landingLine := tt.line(t, 1)
			landingLine.Listen = "::1"
			landing := startServerWith(t, []model.Line{landingLine}, []model.Client{relayAccount}, nil)
			link, err := share.Link(landingLine, relayAccount, "::1")
			if err != nil {
				t.Fatal(err)
			}

			entryLine := realityLineAt(t, 1)
			entryLine.ExitID = 1
			visitor := model.Client{ID: 1, Name: "visitor", Secret: engine.NewUUID(), SubToken: "visitor"}
			relay := startServerWith(t, []model.Line{entryLine}, []model.Client{visitor}, []model.Exit{parseExit(t, 1, 0, link)})

			proxy := xrayLinkClient(nil, nil)(t, entryLine, visitor)
			if err := fetchEventually(proxy); err != nil {
				t.Fatal(err)
			}
			if !logsContain(relay, "[line-1 -> via-1]") {
				t.Error("relay log does not show the line routed to via-1")
			}
			if !logsContain(landing, "accepted tcp:1.1.1.1:443 [line-1 >> direct]") {
				t.Errorf("the landing server never carried the visitor's TCP:\n%s", logs(landing))
			}

			entryLink, err := share.Link(entryLine, visitor, dialHost)
			if err != nil {
				t.Fatal(err)
			}
			udp := startXrayUDPClient(t, xrayOutboundFromLink(t, entryLink, nil), publicDNS)
			if err := dnsAnswer(udp, 20*time.Second); err != nil {
				t.Errorf("%v\nrelay log:\n%s\nlanding log:\n%s", err, logs(relay), logs(landing))
			}
			if !logsContain(landing, "accepted udp:"+publicDNS+" [line-1 >> direct]") {
				t.Errorf("the landing server never carried the visitor's UDP:\n%s", logs(landing))
			}

			time.Sleep(500 * time.Millisecond)
			if tr := queryTraffic(t, landing)[relayAccount.StatsTag()]; tr.Up <= 0 || tr.Down <= 0 {
				t.Errorf("landing counted the relay's traffic as %+v, want non-zero up and down", tr)
			}
		})
	}
}

func logs(s *server) string {
	out := ""
	for _, l := range s.sup.Logs() {
		out += l + "\n"
	}
	return out
}

// TestServerLinesWithoutVisitorsLetNoOneIn: once a line has no visitors left it still holds its
// port, so nothing else takes it, but a link given out before gets nowhere. For Shadowsocks 2022 that
// includes a client holding the server key alone, which every such link carries.
func TestServerLinesWithoutVisitorsLetNoOneIn(t *testing.T) {
	xrayBin(t)
	for _, tt := range []struct {
		name string
		line func(*testing.T, int64) model.Line
	}{{"shadowsocks 2022", ssLineAt}, {"SOCKS5", socksLineAt}} {
		t.Run(tt.name, func(t *testing.T) {
			line := tt.line(t, 1)
			srv := startServerWith(t, []model.Line{line}, nil, nil)
			addr := net.JoinHostPort(dialHost, strconv.Itoa(line.Port))
			if err := dialEventually(addr); err != nil {
				t.Fatalf("the line does not hold its port: %v", err)
			}

			former, _ := clients(engine.NewUUID)
			proxies := []string{exitBuilderClient(nil)(t, line, former)}
			if line.Shadowsocks != nil {
				proxies = append(proxies, startXrayClient(t, map[string]any{"protocol": "shadowsocks", "settings": map[string]any{
					"servers": []any{map[string]any{"address": dialHost, "port": line.Port, "method": line.Shadowsocks.Method, "password": line.Shadowsocks.Key}},
				}}))
			}
			for i, p := range proxies {
				if status, err := fetch(p, publicURL, 8*time.Second); err == nil && status == publicStatus {
					t.Errorf("client %d fetched %s through a line with no visitors\n%s", i, publicURL, logs(srv))
				}
			}
		})
	}
}

// dialEventually waits for a TCP listener at addr while the server finishes starting.
func dialEventually(addr string) error {
	var err error
	for range 50 {
		var c net.Conn
		if c, err = net.DialTimeout("tcp", addr, time.Second); err == nil {
			return c.Close()
		}
		time.Sleep(100 * time.Millisecond)
	}
	return err
}
