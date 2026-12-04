package importxui

import (
	"encoding/json"
	"fmt"
	"net"
	"net/url"
	"strconv"
	"strings"
)

// server is where an outbound dials, and who it says it is there.
type server struct {
	Address  string `json:"address"`
	Port     int    `json:"port"`
	ID       string `json:"id"`
	Flow     string `json:"flow"`
	Enc      string `json:"encryption"`
	Password string `json:"password"`
	Method   string `json:"method"`
	User     string `json:"user"`
	Pass     string `json:"pass"`
}

// outboundServer reads the one server an outbound dials, in the vnext/servers form or the flat
// form newer Xray takes.
func outboundServer(set map[string]json.RawMessage) (server, error) {
	var s server
	raw, _ := json.Marshal(set)
	_ = json.Unmarshal(raw, &s)
	type withUsers struct {
		server
		Users []server `json:"users"`
	}
	var list []withUsers
	for _, k := range []string{"vnext", "servers"} {
		if v, ok := set[k]; ok {
			if err := json.Unmarshal(v, &list); err != nil {
				return s, fmt.Errorf("its %s are not readable", k)
			}
			if len(list) != 1 {
				return s, fmt.Errorf("it has %d servers; an exit dials one", len(list))
			}
			s = list[0].server
			if len(list[0].Users) > 1 {
				return s, fmt.Errorf("it has %d users; an exit dials as one", len(list[0].Users))
			}
			if len(list[0].Users) == 1 {
				u := list[0].Users[0]
				s.ID, s.Flow, s.Enc, s.User, s.Pass = u.ID, u.Flow, u.Enc, u.User, u.Pass
				if u.Password != "" {
					s.Password = u.Password
				}
			}
		}
	}
	if s.Address == "" || s.Port == 0 {
		return s, fmt.Errorf("it names no server address and port")
	}
	return s, nil
}

type xOutStream struct {
	Network  string `json:"network"`
	Security string `json:"security"`
	TLS      *struct {
		ServerName    string   `json:"serverName"`
		Fingerprint   string   `json:"fingerprint"`
		ALPN          []string `json:"alpn"`
		AllowInsecure bool     `json:"allowInsecure"`
	} `json:"tlsSettings"`
	Reality *struct {
		ServerName  string `json:"serverName"`
		Fingerprint string `json:"fingerprint"`
		PublicKey   string `json:"publicKey"`
		Password    string `json:"password"`
		ShortID     string `json:"shortId"`
		SpiderX     string `json:"spiderX"`
	} `json:"realitySettings"`
	WS *struct {
		Path    string            `json:"path"`
		Host    string            `json:"host"`
		Headers map[string]string `json:"headers"`
	} `json:"wsSettings"`
	GRPC *struct {
		ServiceName string `json:"serviceName"`
		Authority   string `json:"authority"`
		MultiMode   bool   `json:"multiMode"`
	} `json:"grpcSettings"`
	XHTTP *struct {
		Path string `json:"path"`
		Host string `json:"host"`
		Mode string `json:"mode"`
	} `json:"xhttpSettings"`
	TCP *struct {
		Header struct {
			Type string `json:"type"`
		} `json:"header"`
	} `json:"tcpSettings"`
	Hysteria *struct {
		Auth string `json:"auth"`
	} `json:"hysteriaSettings"`
	FinalMask *struct {
		UDP []struct {
			Type     string `json:"type"`
			Settings struct {
				Password string `json:"password"`
			} `json:"settings"`
		} `json:"udp"`
	} `json:"finalmask"`
}

// esc percent-encodes a link part the way encodeURIComponent does, which is what the link
// parser expects: a space is %20, never '+'.
func esc(s string) string { return strings.ReplaceAll(url.QueryEscape(s), "+", "%20") }

// shareLink writes the share link of a proxy outbound.
func shareLink(o xOutbound, set map[string]json.RawMessage) (string, error) {
	s, err := outboundServer(set)
	if err != nil {
		return "", err
	}
	var st xOutStream
	if err := json.Unmarshal(orEmptyRaw(o.StreamSettings), &st); err != nil {
		return "", fmt.Errorf("its stream settings are not readable JSON")
	}
	hostPort := net.JoinHostPort(s.Address, strconv.Itoa(s.Port))
	var q []string
	add := func(k, v string) {
		if v != "" {
			q = append(q, k+"="+esc(v))
		}
	}
	stream := func() error {
		network := st.Network
		switch network {
		case "", "tcp", "raw":
			network = "tcp"
			if st.TCP != nil && st.TCP.Header.Type != "" && st.TCP.Header.Type != "none" {
				return fmt.Errorf("TCP header %q is not supported", st.TCP.Header.Type)
			}
		case "ws":
			if st.WS != nil {
				add("path", st.WS.Path)
				host := st.WS.Host
				if host == "" {
					host = st.WS.Headers["Host"]
				}
				add("host", host)
			}
		case "grpc":
			if st.GRPC != nil {
				add("serviceName", st.GRPC.ServiceName)
				add("authority", st.GRPC.Authority)
				if st.GRPC.MultiMode {
					add("mode", "multi")
				}
			}
		case "xhttp", "splithttp":
			network = "xhttp"
			if st.XHTTP != nil {
				add("path", st.XHTTP.Path)
				add("host", st.XHTTP.Host)
				add("mode", st.XHTTP.Mode)
			}
		default:
			return fmt.Errorf("transport %q is not supported", st.Network)
		}
		add("type", network)
		switch st.Security {
		case "", "none":
			add("security", "none")
		case "tls":
			add("security", "tls")
			if st.TLS != nil {
				if st.TLS.AllowInsecure {
					return fmt.Errorf("it skips certificate checks (allowInsecure), which Mintyx exits never do")
				}
				add("sni", st.TLS.ServerName)
				add("fp", st.TLS.Fingerprint)
				add("alpn", strings.Join(st.TLS.ALPN, ","))
			}
		case "reality":
			add("security", "reality")
			if st.Reality == nil {
				return fmt.Errorf("its REALITY settings are missing")
			}
			pbk := st.Reality.PublicKey
			if pbk == "" {
				pbk = st.Reality.Password
			}
			add("sni", st.Reality.ServerName)
			add("fp", st.Reality.Fingerprint)
			add("pbk", pbk)
			add("sid", st.Reality.ShortID)
			add("spx", st.Reality.SpiderX)
		default:
			return fmt.Errorf("security %q is not supported", st.Security)
		}
		return nil
	}
	var link string
	switch o.Protocol {
	case "vless":
		add("encryption", orNone(s.Enc))
		add("flow", s.Flow)
		if err := stream(); err != nil {
			return "", err
		}
		link = "vless://" + esc(s.ID) + "@" + hostPort
	case "trojan":
		if err := stream(); err != nil {
			return "", err
		}
		link = "trojan://" + esc(s.Password) + "@" + hostPort
	case "shadowsocks":
		if st.Network != "" && st.Network != "tcp" && st.Network != "raw" || st.Security != "" && st.Security != "none" {
			return "", fmt.Errorf("Shadowsocks over another transport is not supported")
		}
		link = "ss://" + esc(s.Method) + ":" + esc(s.Password) + "@" + hostPort
	case "socks":
		user := ""
		if s.User != "" {
			user = esc(s.User) + ":" + esc(s.Pass) + "@"
		}
		link = "socks5://" + user + hostPort
	case "hysteria", "hysteria2":
		auth := s.Password
		if st.Hysteria != nil && st.Hysteria.Auth != "" {
			auth = st.Hysteria.Auth
		}
		if st.TLS != nil {
			if st.TLS.AllowInsecure {
				return "", fmt.Errorf("it skips certificate checks (allowInsecure), which Mintyx exits never do")
			}
			add("sni", st.TLS.ServerName)
		}
		if st.FinalMask != nil {
			for _, m := range st.FinalMask.UDP {
				if m.Type != "salamander" {
					return "", fmt.Errorf("UDP mask %q is not supported", m.Type)
				}
				add("obfs", "salamander")
				add("obfs-password", m.Settings.Password)
			}
		}
		link = "hysteria2://" + esc(auth) + "@" + hostPort
	default:
		return "", fmt.Errorf("%s outbounds are not supported", o.Protocol)
	}
	if len(q) > 0 {
		link += "?" + strings.Join(q, "&")
	}
	return link, nil
}

func orNone(s string) string {
	if s == "" {
		return "none"
	}
	return s
}
