//go:build linux && !android

package tun

import (
	"bytes"
	"context"
	"net"
	"os"
	"strings"
	"testing"
	"time"
)

func TestLinuxTunInterfaceName(t *testing.T) {
	if got := linuxTunInterfaceName(""); got != "" {
		t.Fatalf("empty logical name must stay empty, got %q", got)
	}
	if got := linuxTunInterfaceName("jetty-server"); got != "jetty-server" {
		t.Fatalf("short logical name must be preserved, got %q", got)
	}
	peer := "gx-0123456789abcdef0123456789abcdef.gullix"
	if got := linuxTunInterfaceName(peer); got != "gx-0123456789ab" {
		t.Fatalf("peer name mapping: got %q", got)
	}
	if len(linuxTunInterfaceName(peer)) > linuxTunNameMax {
		t.Fatal("peer interface name exceeds Linux IFNAMSIZ")
	}
	longA := linuxTunInterfaceName("some-very-long-non-peer-interface-name")
	longB := linuxTunInterfaceName("another-very-long-non-peer-interface-name")
	if len(longA) > linuxTunNameMax || !strings.HasPrefix(longA, "gx-") || longA == longB {
		t.Fatalf("long name mapping invalid: %q / %q", longA, longB)
	}
	exact15 := "gx-123456789012"
	if got := linuxTunInterfaceName(exact15); got != exact15 {
		t.Fatalf("15-char name must be preserved, got %q", got)
	}
	other15 := "abcdefghijklmno"
	if got := linuxTunInterfaceName(other15); got != other15 {
		t.Fatalf("plain 15-char name must be preserved, got %q", got)
	}
}

// The caller provides a private network namespace and CAP_NET_ADMIN.
func TestLinuxTunPacket(t *testing.T) {
	if os.Getenv("GULLIX_TEST_LINUX_TUN") != "1" {
		t.Skip("requires an isolated Linux network namespace with TUN")
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	device, err := OpenTun(ctx, "", "10.240.49.1", "10.240.49.0/24")
	if err != nil {
		t.Fatal(err)
	}
	defer device.Close()

	conn, err := net.DialUDP("udp4", nil, &net.UDPAddr{IP: net.IPv4(10, 240, 49, 2), Port: 15490})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	payload := []byte("Gullix ARMv7 TUN packet")
	if _, err := conn.Write(payload); err != nil {
		t.Fatal(err)
	}

	timeout := time.AfterFunc(5*time.Second, func() { _ = device.Close() })
	defer timeout.Stop()
	packet := make([]byte, 1500)
	for {
		n, err := device.Read(packet)
		if err != nil {
			t.Fatalf("read UDP packet from %s: %v", device.Name(), err)
		}
		if n >= 20 && packet[0]>>4 == 4 && bytes.HasSuffix(packet[:n], payload) {
			return
		}
	}
}
