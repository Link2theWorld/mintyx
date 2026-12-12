package panel

import (
	"context"
	"io"
	"net"
	"net/http"
	"strconv"
	"sync"
	"time"

	"github.com/coder/websocket"
)

const appDialTimeout = 5 * time.Second

func dialLoopback(ctx context.Context, port int) (net.Conn, error) {
	d := net.Dialer{Timeout: appDialTimeout}
	return d.DialContext(ctx, "tcp", net.JoinHostPort("127.0.0.1", strconv.Itoa(port)))
}

// appTunnel carries one TCP connection to an installed web app's port over a WebSocket. Myntra
// opens such an app through it because its pairing account may forward to the panel's own port
// only. The port is the one GET /api/apps names in the app's `open`, never one the caller picks.
func (s *Server) appTunnel(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	st, ok := s.apps.Get(r.Context(), r.PathValue("id"))
	if !ok {
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
		return
	}
	open := appOpen(st.App, st.Installed)
	if open == nil || open.Kind != "web" {
		writeErr(w, http.StatusConflict, codeConflict, "the app is not installed or has no web page", "state")
		return
	}
	conn, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer conn.CloseNow()

	ctx := r.Context()
	target, err := s.appDial(ctx, open.Port)
	if err != nil {
		_ = conn.Close(websocket.StatusTryAgainLater, "the app does not answer on port "+strconv.Itoa(open.Port))
		return
	}
	stream := websocket.NetConn(ctx, conn, websocket.MessageBinary)
	var once sync.Once
	closeBoth := func() {
		once.Do(func() {
			_ = target.Close()
			_ = stream.Close()
		})
	}
	done := make(chan struct{})
	go func() {
		_, _ = io.Copy(target, stream)
		closeBoth()
		close(done)
	}()
	_, _ = io.Copy(stream, target)
	closeBoth()
	<-done
}
