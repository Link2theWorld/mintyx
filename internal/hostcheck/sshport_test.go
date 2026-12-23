package hostcheck

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"
)

// The head of /proc/net/tcp on Debian 13, with sshd moved to 2222 and another program on 8443.
const procTCP = `  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode                                                     
   0: 00000000:20FB 00000000:0000 0A 00000000:00000000 00:00000000 00000000     0        0 1685923 1 0000000098f358b5 100 0 0 10 0                   
   1: 00000000:08AE 00000000:0000 0A 00000000:00000000 00:00000000 00000000     0        0 1676801 1 000000006541b419 100 0 0 10 0                   
   2: 0100007F:1770 0100007F:9C40 01 00000000:00000000 00:00000000 00000000     0        0 1676802 1 000000006541b41a 100 0 0 10 0                   
`

func fakeProc(t *testing.T) string {
	t.Helper()
	root := t.TempDir()
	for name, text := range map[string]string{
		"net/tcp":  procTCP,
		"300/comm": "sshd\n",
		"301/comm": "nginx\n",
	} {
		p := filepath.Join(root, name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	for link, target := range map[string]string{
		"300/fd/0": "/dev/null", "300/fd/6": "socket:[1676801]",
		// A connection sshd forwards is not a port it listens on.
		"300/fd/9": "socket:[1676802]",
		"301/fd/5": "socket:[1685923]",
	} {
		p := filepath.Join(root, link)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(target, p); err != nil {
			t.Fatal(err)
		}
	}
	return root
}

func TestSSHPorts(t *testing.T) {
	says := func(out string) Runner {
		return func(context.Context) (string, error) { return out, nil }
	}
	fails := func(context.Context) (string, error) { return "", errors.New("exit status 255") }
	const inactive = "Listen=[::]:22 (Stream)\nActiveState=inactive\n\nActiveState=inactive\n"
	for _, tc := range []struct {
		name string
		opts SSHPortOptions
		want []int
	}{
		{"configured, listening and socket unit off", SSHPortOptions{Config: says(debianDefault), Sockets: says(inactive), ProcDir: t.TempDir()}, []int{22}},
		{"moved in the config, not restarted yet", SSHPortOptions{Config: says("port 2022\nlistenaddress [::]:2022\n"), Sockets: says(inactive), ProcDir: fakeProc(t)}, []int{2022, 2222}},
		{"an address with a port of its own", SSHPortOptions{Config: says("port 22\nlistenaddress 192.0.2.1:2200 rdomain vrf0\n"), Sockets: fails, ProcDir: t.TempDir()}, []int{22, 2200}},
		{"systemd listens for it", SSHPortOptions{Config: fails, Sockets: says("Listen=0.0.0.0:2244 (Stream)\nListen=[::]:2244 (Stream)\nActiveState=active\n\nActiveState=inactive\n"), ProcDir: t.TempDir()}, []int{2244}},
		{"nothing to be found", SSHPortOptions{Config: fails, Sockets: fails, ProcDir: t.TempDir()}, []int{22}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := SSHPorts(t.Context(), tc.opts); !slices.Equal(got, tc.want) {
				t.Errorf("SSHPorts = %v, want %v", got, tc.want)
			}
		})
	}
}
