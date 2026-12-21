//go:build darwin && !ios

package tun

import (
	"context"
	"fmt"
	"io"
	"net"
	"os"
	"os/exec"
	"sync"
	"syscall"

	"golang.org/x/sys/unix"
)

const macPacketSize = 65535 + 4

// macOS prepends a four-byte network-order address family to each utun packet.
type macTunDevice struct {
	file *os.File
	name string
	once sync.Once
	done chan struct{}
	rbuf [macPacketSize]byte
	wbuf [macPacketSize]byte
}

func (d *macTunDevice) Read(p []byte) (int, error) {
	n, err := d.file.Read(d.rbuf[:])
	if err != nil {
		return 0, err
	}
	if n < 4 || n-4 > len(p) {
		return 0, io.ErrShortBuffer
	}
	return copy(p, d.rbuf[4:n]), nil
}

func (d *macTunDevice) Write(p []byte) (int, error) {
	if len(p) == 0 || len(p) > len(d.wbuf)-4 {
		return 0, io.ErrShortBuffer
	}
	switch p[0] >> 4 {
	case 4:
		d.wbuf[3] = unix.AF_INET
	case 6:
		d.wbuf[3] = unix.AF_INET6
	default:
		return 0, unix.EAFNOSUPPORT
	}
	copy(d.wbuf[4:], p)
	if _, err := d.file.Write(d.wbuf[:len(p)+4]); err != nil {
		return 0, err
	}
	return len(p), nil
}

func (d *macTunDevice) Name() string { return d.name }

func (d *macTunDevice) Close() error {
	var err error
	d.once.Do(func() { err = d.file.Close(); close(d.done) })
	return err
}

// macOS chooses the utun name. Ordinary GUI cores request a configured device
// from the authorized helper and keep the data path in the unprivileged core.
func OpenTun(ctx context.Context, _, virtualIP, cidr string) (Device, error) {
	var fd int
	var err error
	if os.Geteuid() == 0 {
		fd, err = openMacTun(ctx, virtualIP, cidr)
	} else {
		fd, err = requestMacHelper(macHelperRequest{Action: "open", IP: virtualIP, CIDR: cidr})
	}
	if err != nil {
		return nil, err
	}
	name, err := macTunName(fd)
	if err != nil {
		unix.Close(fd)
		return nil, err
	}
	file := os.NewFile(uintptr(fd), name)
	device := &macTunDevice{file: file, name: name, done: make(chan struct{})}
	go func() {
		select {
		case <-ctx.Done():
			device.Close()
		case <-device.done:
		}
	}()
	return device, nil
}

func macTunName(fd int) (string, error) {
	const sysProtoControl, utunOptionName = 2, 2
	return unix.GetsockoptString(fd, sysProtoControl, utunOptionName)
}

func openMacTun(ctx context.Context, virtualIP, cidr string) (int, error) {
	ip := net.ParseIP(virtualIP)
	_, network, err := net.ParseCIDR(cidr)
	if err != nil || ip == nil || ip.To4() == nil || !network.Contains(ip) {
		return -1, fmt.Errorf("invalid IPv4 TUN address or network")
	}
	const sysProtoControl = 2
	syscall.ForkLock.RLock()
	fd, err := unix.Socket(unix.AF_SYSTEM, unix.SOCK_DGRAM, sysProtoControl)
	if err == nil {
		unix.CloseOnExec(fd)
	}
	syscall.ForkLock.RUnlock()
	if err != nil {
		return -1, err
	}
	if err := configureMacTun(ctx, fd, ip, network); err != nil {
		unix.Close(fd)
		return -1, err
	}
	return fd, nil
}

func configureMacTun(ctx context.Context, fd int, ip net.IP, network *net.IPNet) error {
	var control unix.CtlInfo
	copy(control.Name[:], "com.apple.net.utun_control")
	if err := unix.IoctlCtlInfo(fd, &control); err != nil {
		return err
	}
	if err := unix.Connect(fd, &unix.SockaddrCtl{ID: control.Id}); err != nil {
		return fmt.Errorf("create macOS utun: %w", err)
	}
	if err := unix.SetNonblock(fd, true); err != nil {
		return err
	}
	name, err := macTunName(fd)
	if err != nil {
		return err
	}
	mask := net.IP(network.Mask).String()
	if out, err := exec.CommandContext(ctx, "/sbin/ifconfig", name, "inet", ip.String(), ip.String(), "netmask", mask, "mtu", "1400", "up").CombinedOutput(); err != nil {
		return fmt.Errorf("configure utun: %w: %s", err, out)
	}
	if out, err := exec.CommandContext(ctx, "/sbin/route", "-n", "add", "-net", network.String(), "-interface", name).CombinedOutput(); err != nil {
		return fmt.Errorf("add utun route: %w: %s", err, out)
	}
	return nil
}
