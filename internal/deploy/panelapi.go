package deploy

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/cookiejar"
	"time"
)

// PanelError is an error response from the panel's own API.
type PanelError struct {
	Status  int
	Code    string
	Message string
	Field   string
}

func (e *PanelError) Error() string {
	msg := fmt.Sprintf("the panel answered %d %s: %s", e.Status, e.Code, e.Message)
	if e.Field != "" {
		msg += " (" + e.Field + ")"
	}
	return msg
}

// panelClient talks to the panel on the server's loopback, every connection riding the SSH link.
type panelClient struct {
	http   *http.Client
	addr   string
	bearer string
	// host, when set, is sent as the Host: a panel without publicHost builds share links from it.
	host string
}

func (c *Client) panel() *panelClient { return newPanelClient(PanelAddr, "", c.DialRemote) }

func newPanelClient(addr, bearer string, dial func(context.Context, string) (net.Conn, error)) *panelClient {
	if addr == "" {
		addr = PanelAddr
	}
	var jar http.CookieJar
	if bearer == "" {
		jar, _ = cookiejar.New(nil)
	}
	return &panelClient{
		addr:   addr,
		bearer: bearer,
		http: &http.Client{
			Jar:     jar,
			Timeout: 60 * time.Second,
			Transport: &http.Transport{
				// Proxy stays nil: a proxy from the environment must never see panel traffic.
				DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
					return dial(ctx, addr)
				},
			},
		},
	}
}

func (p *panelClient) close() { p.http.CloseIdleConnections() }

// patient is p, sign-in included, waiting up to wait for each answer instead of a minute.
func (p *panelClient) patient(wait time.Duration) *panelClient {
	c := *p
	h := *p.http
	h.Timeout = wait
	c.http = &h
	return &c
}

func (p *panelClient) do(ctx context.Context, method, path string, in, out any) error {
	var body io.Reader
	if in != nil {
		data, err := json.Marshal(in)
		if err != nil {
			return err
		}
		body = bytes.NewReader(data)
	}
	req, err := http.NewRequestWithContext(ctx, method, "http://"+p.addr+path, body)
	if err != nil {
		return err
	}
	if p.host != "" {
		req.Host = p.host
	}
	if in != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if p.bearer != "" {
		req.Header.Set("Authorization", "Bearer "+p.bearer)
	} else if method != http.MethodGet {
		req.Header.Set("X-Mintyx", "1")
	}
	resp, err := p.http.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return err
	}
	if resp.StatusCode >= 400 {
		pe := &PanelError{Status: resp.StatusCode}
		var envelope struct {
			Error struct{ Code, Message, Field string } `json:"error"`
		}
		if json.Unmarshal(data, &envelope) == nil {
			pe.Code, pe.Message, pe.Field = envelope.Error.Code, envelope.Error.Message, envelope.Error.Field
		}
		return pe
	}
	if out == nil || len(data) == 0 {
		return nil
	}
	return json.Unmarshal(data, out)
}
