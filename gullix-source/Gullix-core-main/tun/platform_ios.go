//go:build ios

package tun

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/netip"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"core/logger"
)

const (
	HostAliases             = false
	bridgeProbeMagicPrefix  = "GULLIX_BRIDGE_PROBE_V1:"
	iosPacketBridgeMaxPeers = 128
)

var (
	iosOverlay    = netip.MustParsePrefix("10.240.0.0/16")
	iosFixedAddr  = netip.MustParseAddr(IOSTunnelLocalIP)
	iosPacketVPN  = &iosPacketBridge{peers: make(map[string]*iosPeer), names: make(map[string]*iosPeer), probe: make(chan []byte, 4)}
	errNoBridge   = errors.New("iOS packet bridge 尚未附接")
	errIOSPeerCap = errors.New("iOS 虚拟 TUN 对端数量已达上限")
)

// PacketBridgeInfo is the Go-side view of the socketpair packet bridge.
type PacketBridgeInfo struct {
	Attached    bool   `json:"attached"`
	Peers       int    `json:"peers"`
	ReadFromOS  uint64 `json:"readFromOS"`
	WroteToOS   uint64 `json:"wroteToOS"`
	Dropped     uint64 `json:"dropped"`
	ProbeEchoes uint64 `json:"probeEchoes"`
}

type iosPacketBridge struct {
	mu     sync.Mutex
	device *packetSocketDevice
	peers  map[string]*iosPeer // remote virtual IP -> peer
	names  map[string]*iosPeer // peer name -> peer
	probe  chan []byte

	readFromOS  atomic.Uint64
	wroteToOS   atomic.Uint64
	dropped     atomic.Uint64
	probeEchoes atomic.Uint64
}

type iosPeer struct {
	bridge    *iosPacketBridge
	name      string
	localIP   netip.Addr
	remoteIP  netip.Addr
	prefix    netip.Prefix
	packets   chan []byte
	done      chan struct{}
	closeOnce sync.Once
}

// BridgeMagic is the datagram prefix the Swift packet bridge echoes for the
// in-process self test.
func BridgeMagic() string { return bridgeProbeMagicPrefix }

// BridgeInfo returns the current Go-side packet bridge counters.
func BridgeInfo() PacketBridgeInfo {
	b := iosPacketVPN
	b.mu.Lock()
	attached := b.device != nil
	peers := len(b.peers)
	b.mu.Unlock()
	return PacketBridgeInfo{
		Attached:    attached,
		Peers:       peers,
		ReadFromOS:  b.readFromOS.Load(),
		WroteToOS:   b.wroteToOS.Load(),
		Dropped:     b.dropped.Load(),
		ProbeEchoes: b.probeEchoes.Load(),
	}
}

// AttachPacketBridge takes ownership of fd and starts reading raw IPv4 packets
// sent by the Swift NEPacketTunnelProvider PacketBridge.
func AttachPacketBridge(fd int) error {
	if fd < 0 {
		return errors.New("invalid packet bridge descriptor")
	}
	if err := syscall.SetNonblock(fd, true); err != nil {
		_ = syscall.Close(fd)
		return fmt.Errorf("设置 packet bridge 非阻塞失败: %w", err)
	}
	file := os.NewFile(uintptr(fd), "gullix-ios-bridge")
	if file == nil {
		_ = syscall.Close(fd)
		return errors.New("包装 packet bridge 描述符失败")
	}
	device := newPacketSocketDevice(file, "gullix-ios-bridge")
	b := iosPacketVPN
	b.mu.Lock()
	if b.device != nil {
		b.mu.Unlock()
		_ = device.Close()
		return errors.New("packet bridge 已附接")
	}
	b.device = device
	b.mu.Unlock()
	go b.readLoop(device)
	logger.Sugar.Infof("iOS packet bridge attached fd=%d", fd)
	return nil
}

// DetachPacketBridge closes the Go side of the socketpair and all virtual peer
// devices. The Extension closes its own side separately.
func DetachPacketBridge() error {
	b := iosPacketVPN
	b.mu.Lock()
	device := b.device
	b.device = nil
	peers := make([]*iosPeer, 0, len(b.peers))
	for _, peer := range b.peers {
		peers = append(peers, peer)
	}
	b.peers = make(map[string]*iosPeer)
	b.names = make(map[string]*iosPeer)
	b.mu.Unlock()

	var closeErr error
	if device != nil {
		closeErr = device.Close()
	}
	for _, peer := range peers {
		_ = peer.Close()
	}
	for {
		select {
		case <-b.probe:
		default:
			logger.Sugar.Infof("iOS packet bridge detached peers=%d", len(peers))
			return closeErr
		}
	}
}

func (b *iosPacketBridge) readLoop(device *packetSocketDevice) {
	buf := make([]byte, 65536)
	magic := []byte(bridgeProbeMagicPrefix)
	for {
		n, err := device.Read(buf)
		if err != nil {
			b.mu.Lock()
			if b.device == device {
				b.device = nil
			}
			b.mu.Unlock()
			return
		}
		if n == 0 {
			continue
		}
		packet := make([]byte, n)
		copy(packet, buf[:n])
		if bytes.HasPrefix(packet, magic) {
			b.probeEchoes.Add(1)
			select {
			case b.probe <- packet:
			default:
			}
			continue
		}
		parsed := parseVPNIPv4(packet)
		if parsed == nil || parsed.address(ipSource) != iosFixedAddr {
			b.dropped.Add(1)
			continue
		}
		peer := b.peerForDestination(parsed.address(ipDestination))
		if peer == nil {
			b.dropped.Add(1)
			continue
		}
		parsed.rewriteAddress(ipSource, peer.localIP)
		select {
		case peer.packets <- packet:
			b.readFromOS.Add(1)
		default:
			b.dropped.Add(1)
		}
	}
}

func (b *iosPacketBridge) peerForDestination(dst netip.Addr) *iosPeer {
	b.mu.Lock()
	defer b.mu.Unlock()
	if peer := b.peers[dst.String()]; peer != nil {
		return peer
	}
	route, ok := VirtualRouteFor(net.IP(dst.AsSlice()))
	if !ok {
		return nil
	}
	if peer := b.peers[route.GatewayIP]; peer != nil {
		return peer
	}
	return b.names[route.Interface]
}

// BridgeProbe sends a magic datagram through the socketpair and waits for the
// Swift PacketBridge to echo it. It validates both write and read paths.
func BridgeProbe(timeout time.Duration) (time.Duration, error) {
	if timeout <= 0 {
		timeout = 2 * time.Second
	}
	b := iosPacketVPN
	b.mu.Lock()
	device := b.device
	b.mu.Unlock()
	if device == nil {
		return 0, errNoBridge
	}
	for {
		select {
		case <-b.probe:
		default:
			goto drained
		}
	}
drained:
	started := time.Now()
	probe := []byte(fmt.Sprintf("%s%d", bridgeProbeMagicPrefix, started.UnixNano()))
	if _, err := device.Write(probe); err != nil {
		return 0, fmt.Errorf("packet bridge 探测写入失败: %w", err)
	}
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	for {
		select {
		case got := <-b.probe:
			if bytes.Equal(got, probe) {
				return time.Since(started), nil
			}
		case <-timer.C:
			return 0, errors.New("packet bridge 回显超时")
		}
	}
}

func StartPlatform(context.Context) error { return nil }

func Ready() bool {
	b := iosPacketVPN
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.device != nil
}

func CheckPermission(context.Context) error {
	if !Ready() {
		return errNoBridge
	}
	return nil
}

func IsAdmin() bool { return false }

func AddHost(string, string) error { return nil }
func RemoveHost(string) error      { return nil }

func OpenTun(context.Context, string, string, string) (Device, error) {
	return nil, errors.New("iOS 需要已协商的对端虚拟地址，请使用 OpenPeer")
}

func OpenPeer(ctx context.Context, name, localIP, remoteIP, cidr string) (Device, error) {
	local, localErr := netip.ParseAddr(strings.TrimSpace(localIP))
	remote, remoteErr := netip.ParseAddr(strings.TrimSpace(remoteIP))
	prefix, prefixErr := netip.ParsePrefix(strings.TrimSpace(cidr))
	if localErr != nil || remoteErr != nil || prefixErr != nil ||
		!local.Is4() || !remote.Is4() || !prefix.Addr().Is4() ||
		prefix.Bits() != 24 || prefix != prefix.Masked() ||
		!iosOverlay.Contains(prefix.Addr()) || !prefix.Contains(local) || !prefix.Contains(remote) ||
		local == remote || local == iosFixedAddr || remote == iosFixedAddr {
		return nil, errors.New("对端返回的 Gullix 虚拟地址无效")
	}
	if name == "" {
		return nil, errors.New("Gullix 虚拟网卡名称不能为空")
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}

	b := iosPacketVPN
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.device == nil {
		return nil, errNoBridge
	}
	if len(b.peers) >= iosPacketBridgeMaxPeers {
		return nil, errIOSPeerCap
	}
	if _, exists := b.names[name]; exists {
		return nil, fmt.Errorf("Gullix 虚拟网卡名称 %q 已被占用", name)
	}
	for _, existing := range b.peers {
		if existing.prefix.Overlaps(prefix) {
			return nil, fmt.Errorf("Gullix 虚拟网段 %s 已被占用", prefix.Masked())
		}
	}
	peer := &iosPeer{
		bridge:   b,
		name:     name,
		localIP:  local,
		remoteIP: remote,
		prefix:   prefix,
		packets:  make(chan []byte, 64),
		done:     make(chan struct{}),
	}
	b.peers[remote.String()] = peer
	b.names[name] = peer
	go func() {
		select {
		case <-ctx.Done():
			_ = peer.Close()
		case <-peer.done:
		}
	}()
	logger.Sugar.Infof("iOS 虚拟 TUN 已建立: %s local=%s remote=%s cidr=%s", name, local, remote, prefix)
	return peer, nil
}

func (p *iosPeer) Name() string { return p.name }

func (p *iosPeer) Read(buffer []byte) (int, error) {
	select {
	case <-p.done:
		return 0, os.ErrClosed
	default:
	}
	select {
	case <-p.done:
		return 0, os.ErrClosed
	case packet := <-p.packets:
		if len(packet) > len(buffer) {
			return 0, io.ErrShortBuffer
		}
		return copy(buffer, packet), nil
	}
}

func (p *iosPeer) Write(buffer []byte) (int, error) {
	select {
	case <-p.done:
		return 0, os.ErrClosed
	default:
	}
	packet := parseVPNIPv4(buffer)
	if packet == nil {
		return len(buffer), nil
	}
	if packet.address(ipDestination) != p.localIP {
		return len(buffer), nil
	}
	packet.rewriteAddress(ipDestination, iosFixedAddr)

	b := p.bridge
	b.mu.Lock()
	device := b.device
	b.mu.Unlock()
	if device == nil {
		return 0, os.ErrClosed
	}
	n, err := device.Write(packet)
	if err != nil {
		return n, err
	}
	if n != len(packet) {
		return n, io.ErrShortWrite
	}
	b.wroteToOS.Add(1)
	return len(buffer), nil
}

func (p *iosPeer) Close() error {
	p.closeOnce.Do(func() {
		close(p.done)
		b := p.bridge
		b.mu.Lock()
		if b.peers[p.remoteIP.String()] == p {
			delete(b.peers, p.remoteIP.String())
		}
		if b.names[p.name] == p {
			delete(b.names, p.name)
		}
		b.mu.Unlock()
		logger.Sugar.Infof("iOS 虚拟 TUN 已关闭: %s", p.name)
	})
	return nil
}
