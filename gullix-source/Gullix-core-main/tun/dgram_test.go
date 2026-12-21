//go:build unix

package tun

import (
	"bytes"
	"os"
	"testing"
	"time"

	"golang.org/x/sys/unix"
)

func TestPacketSocketDevicePreservesDatagramBoundaries(t *testing.T) {
	fds, err := unix.Socketpair(unix.AF_UNIX, unix.SOCK_DGRAM, 0)
	if err != nil {
		t.Fatal(err)
	}
	if err := unix.SetNonblock(fds[0], true); err != nil {
		unix.Close(fds[0])
		unix.Close(fds[1])
		t.Fatal(err)
	}
	device := newPacketSocketDevice(os.NewFile(uintptr(fds[0]), "bridge-test"), "bridge-test")
	peer := os.NewFile(uintptr(fds[1]), "peer-test")
	defer device.Close()
	defer peer.Close()

	first := []byte{0x45, 0x00, 0x00, 0x14, 0x01, 0x02, 0x03, 0x04}
	second := []byte("second-datagram")
	if _, err := peer.Write(first); err != nil {
		t.Fatal(err)
	}
	if _, err := peer.Write(second); err != nil {
		t.Fatal(err)
	}

	buffer := make([]byte, 1024)
	n, err := device.Read(buffer)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(buffer[:n], first) {
		t.Fatalf("first datagram = %x, want %x", buffer[:n], first)
	}
	n, err = device.Read(buffer)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(buffer[:n], second) {
		t.Fatalf("second datagram = %q, want %q", buffer[:n], second)
	}
}

func TestPacketSocketDeviceCloseUnblocksRead(t *testing.T) {
	fds, err := unix.Socketpair(unix.AF_UNIX, unix.SOCK_DGRAM, 0)
	if err != nil {
		t.Fatal(err)
	}
	if err := unix.SetNonblock(fds[0], true); err != nil {
		unix.Close(fds[0])
		unix.Close(fds[1])
		t.Fatal(err)
	}
	device := newPacketSocketDevice(os.NewFile(uintptr(fds[0]), "bridge-close-test"), "bridge-close-test")
	peer := os.NewFile(uintptr(fds[1]), "peer-close-test")
	defer peer.Close()

	done := make(chan error, 1)
	go func() {
		_, err := device.Read(make([]byte, 64))
		done <- err
	}()
	time.Sleep(50 * time.Millisecond)
	if err := device.Close(); err != nil {
		t.Fatal(err)
	}
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("blocked read returned without an error after Close")
		}
	case <-time.After(time.Second):
		t.Fatal("blocked read did not unblock after Close")
	}
	if _, err := device.Write([]byte{0x45}); err == nil {
		t.Fatal("write after Close succeeded")
	}
}

func TestPacketSocketDeviceRejectsEmptyWrites(t *testing.T) {
	device := &packetSocketDevice{file: nil, name: "empty"}
	if _, err := device.Write(nil); err == nil {
		t.Fatal("empty write was accepted")
	}
	if _, err := device.Read(nil); err == nil {
		t.Fatal("empty read buffer was accepted")
	}
}
