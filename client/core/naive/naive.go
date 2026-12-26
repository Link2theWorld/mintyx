//go:build with_naive

package naive

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"strconv"
	"sync"

	"github.com/metacubex/mihomo/adapter/outbound"
	N "github.com/metacubex/mihomo/common/net"
	"github.com/metacubex/mihomo/component/resolver"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/log"

	M "github.com/metacubex/sing/common/metadata"
	"github.com/metacubex/sing/common/uot"
	mDNS "github.com/miekg/dns"
	"github.com/sagernet/cronet-go"
	_ "github.com/sagernet/cronet-go/all"
	sM "github.com/sagernet/sing/common/metadata"
	sN "github.com/sagernet/sing/common/network"
)

// Built says whether this core can dial a naive node.
const Built = true

type Naive struct {
	*outbound.Base
	option    *Option
	client    *cronet.NaiveClient
	startOnce sync.Once
	startErr  error
}

func New(option Option) (*Naive, error) {
	if option.Server == "" {
		return nil, errors.New("naive: server is required")
	}
	if option.Port == 0 {
		option.Port = 443
	}
	if err := loadLibrary(); err != nil {
		return nil, err
	}
	quicCC, err := quicCongestionControl(option.QUICCongestionControl)
	if err != nil {
		return nil, err
	}
	roots, err := option.trustedRoots()
	if err != nil {
		return nil, err
	}
	var echConfigList []byte
	if option.ECHOpts.Enable && option.ECHOpts.Config != "" {
		echConfigList, err = base64.StdEncoding.DecodeString(option.ECHOpts.Config)
		if err != nil {
			return nil, fmt.Errorf("naive: decode ech config: %w", err)
		}
	}

	n := &Naive{
		Base: outbound.NewBase(outbound.BaseOption{
			Name:         option.Name,
			Addr:         net.JoinHostPort(option.Server, strconv.Itoa(option.Port)),
			Type:         C.Naive,
			ProviderName: option.ProviderName,
			UDP:          option.UDPOverTCP,
			TFO:          option.TFO,
			MPTCP:        option.MPTCP,
			Interface:    option.Interface,
			RoutingMark:  option.RoutingMark,
			Prefer:       option.IPVersion,
		}),
		option: &option,
	}
	cDialer := option.NewDialer(n.DialOptions())

	n.client, err = cronet.NewNaiveClient(cronet.NaiveClientOptions{
		ServerAddress:           sM.ParseSocksaddrHostPort(option.Server, uint16(option.Port)),
		ServerName:              option.SNI,
		Username:                option.Username,
		Password:                option.Password,
		InsecureConcurrency:     option.InsecureConcurrency,
		ExtraHeaders:            option.ExtraHeaders,
		TrustedRootCertificates: roots,
		DNSResolver:             exchange,
		Logger:                  logger{name: option.Name},
		Dialer:                  singDialer{dialer: cDialer},
		ECHEnabled:              option.ECHOpts.Enable,
		ECHConfigList:           echConfigList,
		ECHQueryServerName:      option.ECHOpts.QueryServerName,
		QUIC:                    option.QUIC,
		QUICCongestionControl:   quicCC,
	})
	if err != nil {
		return nil, err
	}
	return n, nil
}

func newAdapter(option Option) (outbound.ProxyAdapter, error) {
	return New(option)
}

// The Chromium engine starts on first use, so a subscription with many naive
// nodes costs nothing until one of them carries traffic.
func (n *Naive) start() error {
	n.startOnce.Do(func() {
		n.startErr = n.client.Start()
		if n.startErr == nil {
			log.Infoln("[Naive](%s) started, cronet %s", n.Name(), n.client.Engine().Version())
		}
	})
	return n.startErr
}

func (n *Naive) dial(ctx context.Context, host string, port uint16) (net.Conn, error) {
	if err := n.start(); err != nil {
		return nil, err
	}
	return n.client.DialEarly(ctx, sM.ParseSocksaddrHostPort(host, port))
}

func (n *Naive) DialContext(ctx context.Context, metadata *C.Metadata) (C.Conn, error) {
	c, err := n.dial(ctx, metadata.String(), metadata.DstPort)
	if err != nil {
		return nil, err
	}
	return outbound.NewConn(c, n), nil
}

func (n *Naive) ListenPacketContext(ctx context.Context, metadata *C.Metadata) (C.PacketConn, error) {
	if !n.option.UDPOverTCP {
		return nil, fmt.Errorf("naive: UDP needs udp-over-tcp: %w", C.ErrNotSupport)
	}
	if err := n.ResolveUDP(ctx, metadata); err != nil {
		return nil, err
	}
	request := uot.RequestDestination(uot.Version)
	c, err := n.dial(ctx, request.AddrString(), request.Port)
	if err != nil {
		return nil, err
	}
	destination := M.SocksaddrFromNet(metadata.UDPAddr())
	packetConn := uot.NewLazyConn(c, uot.Request{Destination: destination})
	return outbound.NewPacketConn(N.NewThreadSafePacketConn(packetConn), n), nil
}

func (n *Naive) SupportUOT() bool {
	return n.option.UDPOverTCP
}

func (n *Naive) ProxyInfo() C.ProxyInfo {
	info := n.Base.ProxyInfo()
	info.DialerProxy = n.option.DialerProxy
	return info
}

func (n *Naive) Close() error {
	return n.client.Close()
}

func quicCongestionControl(name string) (cronet.QUICCongestionControl, error) {
	switch name {
	case "":
		return cronet.QUICCongestionControlDefault, nil
	case "bbr":
		return cronet.QUICCongestionControlBBR, nil
	case "bbr2":
		return cronet.QUICCongestionControlBBRv2, nil
	case "cubic":
		return cronet.QUICCongestionControlCubic, nil
	case "reno":
		return cronet.QUICCongestionControlReno, nil
	}
	return "", fmt.Errorf("naive: unknown quic-congestion-control %q", name)
}

// Chromium resolves through this only for names other than the server's own,
// which the dialer resolves; it reads the resolver each time because the
// proxies are built before the DNS module.
func exchange(ctx context.Context, request *mDNS.Msg) *mDNS.Msg {
	r := resolver.ProxyServerHostResolver
	if r == nil {
		r = resolver.DefaultResolver
	}
	if r != nil {
		if response, err := r.ExchangeContext(ctx, request); err == nil {
			return response
		}
	}
	response := new(mDNS.Msg)
	response.SetRcode(request, mDNS.RcodeServerFailure)
	return response
}

type singDialer struct {
	dialer C.Dialer
}

func (d singDialer) DialContext(ctx context.Context, network string, destination sM.Socksaddr) (net.Conn, error) {
	return d.dialer.DialContext(ctx, network, destination.String())
}

func (d singDialer) ListenPacket(ctx context.Context, destination sM.Socksaddr) (net.PacketConn, error) {
	addrPort := destination.AddrPort()
	if destination.IsFqdn() {
		ips, err := resolver.LookupIPWithResolver(ctx, destination.Fqdn, resolver.ProxyServerHostResolver)
		if err != nil {
			return nil, err
		}
		addrPort = netip.AddrPortFrom(ips[0], destination.Port)
	}
	return d.dialer.ListenPacket(ctx, "udp", "", addrPort)
}

var _ sN.Dialer = singDialer{}

type logger struct {
	name string
}

func (l logger) prefix(args []any) string {
	return fmt.Sprintf("[Naive](%s) %s", l.name, fmt.Sprint(args...))
}

func (l logger) Trace(args ...any) { log.Debugln("%s", l.prefix(args)) }
func (l logger) Debug(args ...any) { log.Debugln("%s", l.prefix(args)) }
func (l logger) Info(args ...any)  { log.Infoln("%s", l.prefix(args)) }
func (l logger) Warn(args ...any)  { log.Warnln("%s", l.prefix(args)) }
func (l logger) Error(args ...any) { log.Errorln("%s", l.prefix(args)) }
func (l logger) Fatal(args ...any) { log.Errorln("%s", l.prefix(args)) }
func (l logger) Panic(args ...any) { log.Errorln("%s", l.prefix(args)) }

func (l logger) TraceContext(_ context.Context, args ...any) { l.Trace(args...) }
func (l logger) DebugContext(_ context.Context, args ...any) { l.Debug(args...) }
func (l logger) InfoContext(_ context.Context, args ...any)  { l.Info(args...) }
func (l logger) WarnContext(_ context.Context, args ...any)  { l.Warn(args...) }
func (l logger) ErrorContext(_ context.Context, args ...any) { l.Error(args...) }
func (l logger) FatalContext(_ context.Context, args ...any) { l.Fatal(args...) }
func (l logger) PanicContext(_ context.Context, args ...any) { l.Panic(args...) }
