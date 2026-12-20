package killswitch

import "testing"

func TestDHCPServersStayOnTheLocalNetwork(t *testing.T) {
	for _, server := range dhcpServers {
		if !isLocal(server) {
			t.Errorf("DHCP passes to %s, which is off the local network", server)
		}
	}
}
