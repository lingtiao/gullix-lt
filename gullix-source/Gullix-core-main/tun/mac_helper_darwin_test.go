//go:build darwin && !ios

package tun

import (
	"context"
	"net"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"
)

func TestMacHelperAcceptsOnlyGullixRoutesAndAliases(t *testing.T) {
	host := "gx-" + strings.Repeat("a", 32) + ".gullix"
	for _, tc := range []struct {
		request macHelperRequest
		want    bool
	}{
		{macHelperRequest{Action: "open", IP: "10.240.4.2", CIDR: "10.240.4.0/24"}, true},
		{macHelperRequest{Action: "open", IP: "10.240.4.2", CIDR: "10.240.4.2/24"}, false},
		{macHelperRequest{Action: "open", IP: "10.240.4.0", CIDR: "10.240.4.0/24"}, false},
		{macHelperRequest{Action: "open", IP: "10.240.4.255", CIDR: "10.240.4.0/24"}, false},
		{macHelperRequest{Action: "open", IP: "10.240.4.2", CIDR: "0.0.0.0/0"}, false},
		{macHelperRequest{Action: "open", IP: "192.168.1.1", CIDR: "192.168.1.0/24"}, false},
		{macHelperRequest{Action: "alias", IP: "10.240.4.1", Host: host}, true},
		{macHelperRequest{Action: "alias", IP: "10.240.4.1", Host: host + "\nlocalhost"}, false},
		{macHelperRequest{Action: "unalias", Host: "localhost"}, false},
		{macHelperRequest{Action: "unalias", Host: host}, true},
	} {
		if tc.request.valid() != tc.want {
			t.Errorf("%+v validity != %t", tc.request, tc.want)
		}
	}
}

func TestMacHelperCancellationDoesNotAuthorizeTUN(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("app core is intentionally tested as a non-root user")
	}
	if Ready() {
		t.Fatal("helper must not be preauthorized")
	}
	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	err := authorizeMacHelper(ctx, func(string, string, string) *exec.Cmd {
		return exec.Command("/usr/bin/printf", "%s", macHelperCancelled)
	})
	if err == nil || !strings.Contains(err.Error(), "authorization cancelled") || Ready() {
		t.Fatalf("cancellation = %v, ready=%t", err, Ready())
	}
}

func TestMacHelperTransfersAnUtunDescriptor(t *testing.T) {
	binary := os.Getenv("GULLIX_MAC_TUN_TEST_BINARY")
	if binary == "" {
		t.Skip("set GULLIX_MAC_TUN_TEST_BINARY to test an authorized helper process")
	}
	if os.Geteuid() == 0 {
		t.Fatal("run the test as a normal user with passwordless sudo for the helper")
	}
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Second)
	defer cancel()
	err := authorizeMacHelper(ctx, func(socket, uid, pid string) *exec.Cmd {
		return exec.Command("/usr/bin/sudo", "-n", binary, "--macos-tun-helper", socket, uid, pid)
	})
	if err != nil {
		t.Fatal(err)
	}
	client := macHelperConn.Load()
	defer client.Close()
	if fd, err := exchangeMacHelper(client, macHelperRequest{Action: "open", IP: "10.240.254.1", CIDR: "0.0.0.0/0"}); err == nil || fd >= 0 {
		t.Fatal("helper accepted an out-of-scope route")
	}
	link, err := OpenPeer(ctx, "", "10.240.254.1", "10.240.254.2", "10.240.254.0/24")
	if err != nil {
		t.Fatal(err)
	}
	defer link.Close()
	name := link.Name()
	if !strings.HasPrefix(name, "utun") {
		t.Fatalf("transferred adapter = %q", name)
	}
	iface, err := net.InterfaceByName(name)
	if err != nil {
		t.Fatal(err)
	}
	addresses, err := iface.Addrs()
	if err != nil {
		t.Fatal(err)
	}
	configured := false
	for _, addr := range addresses {
		if addr.String() == "10.240.254.1/24" {
			configured = true
		}
	}
	if !configured {
		t.Fatalf("missing configured adapter address: %v", addresses)
	}
	ping := exec.CommandContext(t.Context(), "/sbin/ping", "-c", "1", "-W", "1000", "10.240.254.2")
	if err := ping.Start(); err != nil {
		t.Fatal(err)
	}
	defer ping.Wait()
	device := link.(*macTunDevice)
	if err := device.file.SetReadDeadline(time.Now().Add(3 * time.Second)); err != nil {
		t.Fatal(err)
	}
	packet := make([]byte, 1500)
	if n, err := device.Read(packet); err != nil || n < 20 || packet[0]>>4 != 4 {
		t.Fatalf("failed to read outbound utun IPv4 packet: %d, %v", n, err)
	}
	host := "gx-" + strings.Repeat("f", 32) + ".gullix"
	if err := AddHost("10.240.254.2", host); err != nil {
		t.Fatal(err)
	}
	hosts, err := os.ReadFile(hostsFilePath)
	if err != nil || !strings.Contains(string(hosts), host) {
		t.Fatalf("helper did not install the peer alias: %v", err)
	}
	_ = client.Close()
	for Ready() && ctx.Err() == nil {
		time.Sleep(20 * time.Millisecond)
	}
	hosts, err = os.ReadFile(hostsFilePath)
	if Ready() || err != nil || strings.Contains(string(hosts), host) {
		t.Fatalf("helper or its alias remained after core disconnect: %v", err)
	}
}
