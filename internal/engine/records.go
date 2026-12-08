package engine

import (
	"bytes"
	"crypto/rand"
	"net"
	"os"
	"strings"
)

// recordBuffer holds one Xray log record. The longest a client can make is a REALITY failure,
// which carries the server name it sent: up to 64 KiB.
const recordBuffer = 256 << 10

// xrayRecords carries Xray's standard output one datagram per write. Xray writes each log record
// in one write, and what a client sent can sit inside a record, line breaks included: through a
// pipe that text would read as lines of its own, and could pass for records Xray never wrote,
// such as a failed sign-in from an address the client picked.
type xrayRecords struct {
	// child is Xray's standard output; the panel keeps it open to put end in behind Xray's records.
	child *os.File
	conn  *net.UnixConn
	// end marks the last datagram. A datagram socket has no end of file, and Xray cannot know it.
	end  []byte
	done chan struct{}
}

func newXrayRecords() (*xrayRecords, error) {
	child, conn, err := openRecordSocket()
	if err != nil {
		return nil, err
	}
	end := make([]byte, 16)
	_, _ = rand.Read(end)
	return &xrayRecords{child: child, conn: conn, end: end, done: make(chan struct{})}, nil
}

// read hands each record to emit, in order, until finish.
func (r *xrayRecords) read(emit func([]byte)) {
	defer close(r.done)
	buf := make([]byte, recordBuffer)
	for {
		n, err := r.conn.Read(buf)
		if err != nil || bytes.Equal(buf[:n], r.end) {
			return
		}
		if n > 0 {
			emit(buf[:n])
		}
	}
}

// finish, once Xray has exited, waits until everything it wrote has been read, then closes the
// socket.
func (r *xrayRecords) finish() {
	if _, err := r.child.Write(r.end); err != nil {
		r.conn.Close()
	}
	<-r.done
	r.close()
}

func (r *xrayRecords) close() {
	r.child.Close()
	r.conn.Close()
}

// maxRecordLines is how many lines of one record Logs keeps after the first.
const maxRecordLines = 16

// record takes one whole Xray log record. Only its first line is Xray's own start of a record, so
// only that goes to onLine. The lines after it, such as a server name a client sent with line
// breaks in it, stay in Logs indented under it, and only when Logs keeps the first.
func (w *lineWriter) record(p []byte) {
	text := strings.TrimRight(string(p), "\r\n")
	first, rest, _ := strings.Cut(text, "\n")
	first = clipLine(strings.TrimSuffix(first, "\r"))
	if w.onLine != nil && !w.onLine(first) {
		return
	}
	w.ring.add(first)
	for i := 0; rest != ""; i++ {
		if i == maxRecordLines {
			w.ring.add("  …")
			break
		}
		var line string
		line, rest, _ = strings.Cut(rest, "\n")
		w.ring.add("  " + clipLine(strings.TrimSuffix(line, "\r")))
	}
}

func clipLine(s string) string {
	if len(s) <= maxLogLine {
		return s
	}
	return strings.ToValidUTF8(s[:maxLogLine], "") + "…"
}
