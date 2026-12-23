package hostapps

import (
	"cmp"
	"context"
	"encoding/json"
	"fmt"
	"math"
	"net/netip"
	"runtime"
	"strconv"
	"time"
)

// Speed is what iPerf3 measured between this server and another machine, as the receiving side
// counted it.
type Speed struct {
	BitsPerSecond float64
	Retransmits   int64
	Samples       []SpeedSample
}

// SpeedSample is the speed over the second that ended Second seconds into the test.
type SpeedSample struct {
	Second        int
	BitsPerSecond float64
}

const (
	iperf3ID = "iperf3"
	// iperf3Seconds is how long a test sends; iperf3Wait leaves time to connect and finish. iPerf3's
	// own limit on connecting does not cover a machine that takes the connection and says nothing.
	iperf3Seconds = 10
	iperf3Connect = 5 * time.Second
	iperf3Wait    = 25 * time.Second
)

// iperf3Command runs iPerf3 as nobody, since it talks to machines the panel knows nothing about,
// and has the kernel kill it when the panel is gone, however that went.
var iperf3Command = []string{"--reuid=nobody", "--regid=nogroup", "--clear-groups", "--no-new-privs", "--pdeathsig=KILL", "iperf3"}

func (m *Manager) iperf3(ctx context.Context, args ...string) ([]byte, error) {
	// The kernel's idea of the parent is the thread that started the process.
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	return m.tool(ctx, nil, "setpriv", append(iperf3Command[:len(iperf3Command):len(iperf3Command)], args...)...)
}

// Iperf3Ready is nil when a speed test can be run.
func (m *Manager) Iperf3Ready(ctx context.Context) error {
	if m.Unsupported() != "" {
		return ErrUnsupported
	}
	if st, _ := m.Get(ctx, iperf3ID); !st.Installed {
		return ErrState
	}
	return nil
}

// ServeIperf3 waits on port for one speed test and returns when it is over or ctx is done, with
// iPerf3 ended either way.
func (m *Manager) ServeIperf3(ctx context.Context, port int) error {
	_, err := m.iperf3(ctx, "-s", "-1", "-p", strconv.Itoa(port))
	if ctx.Err() != nil {
		return nil
	}
	return err
}

// RunIperf3 measures the speed to the iPerf3 waiting at host, or from it when reverse is set.
func (m *Manager) RunIperf3(ctx context.Context, host netip.Addr, port int, reverse bool) (Speed, error) {
	if err := m.Iperf3Ready(ctx); err != nil {
		return Speed{}, err
	}
	run, cancel := context.WithTimeout(ctx, iperf3Wait)
	defer cancel()
	args := []string{"-J", "-t", strconv.Itoa(iperf3Seconds), "--connect-timeout", strconv.FormatInt(iperf3Connect.Milliseconds(), 10), "-p", strconv.Itoa(port)}
	if reverse {
		args = append(args, "-R")
	}
	out, err := m.iperf3(run, append(args, "-c", host.String())...)
	if ctx.Err() != nil {
		return Speed{}, ctx.Err()
	}
	if run.Err() != nil {
		return Speed{}, &ToolError{Command: iperf3ID, Output: "no result from " + netip.AddrPortFrom(host, uint16(port)).String() + " in " + iperf3Wait.String()}
	}
	speed, failed, perr := parseIperf3(out)
	if failed != "" {
		return Speed{}, &ToolError{Command: iperf3ID, Output: failed}
	}
	return speed, cmp.Or(err, perr)
}

// parseIperf3 reads a client's -J report. With -J iPerf3 says why it failed in the report, not on
// stderr.
func parseIperf3(out []byte) (speed Speed, failed string, err error) {
	type sum struct {
		End           float64 `json:"end"`
		Seconds       float64 `json:"seconds"`
		BitsPerSecond float64 `json:"bits_per_second"`
		Retransmits   int64   `json:"retransmits"`
	}
	var doc struct {
		Intervals []struct {
			Sum sum `json:"sum"`
		} `json:"intervals"`
		End struct {
			Sent     sum `json:"sum_sent"`
			Received sum `json:"sum_received"`
		} `json:"end"`
		Error string `json:"error"`
	}
	if err := json.Unmarshal(out, &doc); err != nil {
		return Speed{}, "", fmt.Errorf("hostapps: read iperf3's report: %w", err)
	}
	if doc.Error != "" {
		return Speed{}, doc.Error, nil
	}
	speed = Speed{BitsPerSecond: doc.End.Received.BitsPerSecond, Retransmits: doc.End.Sent.Retransmits, Samples: []SpeedSample{}}
	for _, i := range doc.Intervals {
		// What is left after the last whole second is too short to say anything.
		if i.Sum.Seconds >= 0.5 {
			speed.Samples = append(speed.Samples, SpeedSample{Second: int(math.Round(i.Sum.End)), BitsPerSecond: i.Sum.BitsPerSecond})
		}
	}
	return speed, "", nil
}
