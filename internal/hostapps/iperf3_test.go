package hostapps

import (
	"context"
	"errors"
	"io"
	"net/netip"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
)

// What iPerf3 3.18 printed on Debian 13, without the parts nobody reads.
const iperf3Report = `{
	"start":	{"connected":	[{"socket":	5, "local_host":	"192.0.2.10", "local_port":	39260, "remote_host":	"203.0.113.5", "remote_port":	28811}], "version":	"iperf 3.18"},
	"intervals":	[{
			"streams":	[{"socket":	5, "start":	0, "end":	1.001209, "seconds":	1.001209020614624, "bytes":	117440512, "bits_per_second":	938400000.5, "retransmits":	3, "omitted":	false, "sender":	true}],
			"sum":	{"start":	0, "end":	1.001209, "seconds":	1.001209020614624, "bytes":	117440512, "bits_per_second":	938400000.5, "retransmits":	3, "omitted":	false, "sender":	true}
		}, {
			"streams":	[],
			"sum":	{"start":	1.001209, "end":	2.000091, "seconds":	0.9988820247650146, "bytes":	117440512, "bits_per_second":	940000000, "retransmits":	1, "omitted":	false, "sender":	true}
		}, {
			"streams":	[],
			"sum":	{"start":	2.000091, "end":	2.004, "seconds":	0.003909, "bytes":	0, "bits_per_second":	0, "retransmits":	0, "omitted":	false, "sender":	true}
		}],
	"end":	{
		"streams":	[],
		"sum_sent":	{"start":	0, "end":	2.004, "seconds":	2.004, "bytes":	234881024, "bits_per_second":	937600000, "retransmits":	4, "sender":	true},
		"sum_received":	{"start":	0, "end":	2.02, "seconds":	2.02, "bytes":	234000000, "bits_per_second":	926700000, "sender":	true},
		"cpu_utilization_percent":	{"host_total":	45.4}
	}
}`

func TestRunIperf3(t *testing.T) {
	var ran string
	m := toolHost(func(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
		ran = name + " " + strings.Join(args, " ")
		return []byte(iperf3Report), nil, nil
	})
	got, err := m.RunIperf3(context.Background(), netip.MustParseAddr("2001:db8::5"), 28811, true)
	if err != nil {
		t.Fatal(err)
	}
	if got.BitsPerSecond != 926700000 || got.Retransmits != 4 || !slices.Equal(got.Samples, []SpeedSample{{1, 938400000.5}, {2, 940000000}}) {
		t.Fatalf("speed = %+v", got)
	}
	const as = "setpriv --reuid=nobody --regid=nogroup --clear-groups --no-new-privs --pdeathsig=KILL iperf3 "
	if want := as + "-J -t 10 --connect-timeout 5000 -p 28811 -R -c 2001:db8::5"; ran != want {
		t.Fatalf("ran %q", ran)
	}
}

func TestRunIperf3Fails(t *testing.T) {
	failed := errors.New("exit status 1")
	for name, tc := range map[string]struct{ stdout, stderr, want string }{
		"refused":    {`{"start":{"connected":[]},"intervals":[],"end":{},"error":"unable to connect to server: Connection refused"}`, "", "unable to connect to server: Connection refused"},
		"no setpriv": {"", "setpriv: failed to parse reuid: 'nobody'", "setpriv: failed to parse reuid: 'nobody'"},
	} {
		t.Run(name, func(t *testing.T) {
			m := toolHost(func(context.Context, io.Reader, string, ...string) ([]byte, []byte, error) {
				return []byte(tc.stdout), []byte(tc.stderr), failed
			})
			var te *ToolError
			if _, err := m.RunIperf3(context.Background(), netip.MustParseAddr("203.0.113.5"), 28811, false); !errors.As(err, &te) || te.Output != tc.want {
				t.Fatalf("err = %v", err)
			}
		})
	}
}

// A machine that takes the connection and says nothing does not hold the test up for ever.
func TestRunIperf3GivesUp(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		m := toolHost(func(ctx context.Context, _ io.Reader, _ string, _ ...string) ([]byte, []byte, error) {
			<-ctx.Done()
			return nil, nil, errors.New("signal: killed")
		})
		var te *ToolError
		if _, err := m.RunIperf3(context.Background(), netip.MustParseAddr("203.0.113.5"), 28811, false); !errors.As(err, &te) || te.Output != "no result from 203.0.113.5:28811 in 25s" {
			t.Fatalf("err = %v", err)
		}
		// A caller who went away is no failure of iPerf3's.
		ctx, cancel := context.WithCancel(context.Background())
		cancel()
		if _, err := m.RunIperf3(ctx, netip.MustParseAddr("203.0.113.5"), 28811, false); !errors.Is(err, context.Canceled) {
			t.Fatalf("err = %v", err)
		}
	})
}

func TestServeIperf3(t *testing.T) {
	var ran string
	m := toolHost(func(ctx context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
		ran = name + " " + strings.Join(args, " ")
		if ctx.Err() != nil {
			return nil, nil, errors.New("signal: killed")
		}
		return nil, []byte("iperf3: error - unable to start listener for connections: Address already in use\niperf3: exiting\n"), errors.New("exit status 1")
	})
	var te *ToolError
	if err := m.ServeIperf3(context.Background(), 28811); !errors.As(err, &te) || !strings.Contains(te.Output, "Address already in use") {
		t.Fatalf("err = %v", err)
	}
	if !strings.HasSuffix(ran, " --pdeathsig=KILL iperf3 -s -1 -p 28811") {
		t.Fatalf("ran %q", ran)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := m.ServeIperf3(ctx, 28811); err != nil {
		t.Fatalf("stopped: %v", err)
	}
}
