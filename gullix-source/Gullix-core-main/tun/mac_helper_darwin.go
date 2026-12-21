//go:build darwin && !ios

package tun

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"os"
	"regexp"
	"strconv"
	"time"

	"golang.org/x/sys/unix"
)

const macHelperLineLimit = 1024

type macHelperRequest struct {
	Action string `json:"action"`
	IP     string `json:"ip,omitempty"`
	CIDR   string `json:"cidr,omitempty"`
	Host   string `json:"host,omitempty"`
}

var (
	macTunNetwork = netip.MustParsePrefix("10.240.0.0/16")
	macTunHost    = regexp.MustCompile(`^gx-[0-9a-f]{32}\.gullix$`)
)

func validMacTunIP(ip netip.Addr) bool {
	if !macTunNetwork.Contains(ip) {
		return false
	}
	last := ip.As4()[3]
	return last != 0 && last != 255
}

func (r macHelperRequest) valid() bool {
	ip, _ := netip.ParseAddr(r.IP)
	switch r.Action {
	case "open":
		subnet, err := netip.ParsePrefix(r.CIDR)
		return err == nil && subnet.Bits() == 24 && subnet == subnet.Masked() &&
			validMacTunIP(ip) && subnet.Contains(ip) && r.Host == ""
	case "alias":
		return validMacTunIP(ip) && macTunHost.MatchString(r.Host) && r.CIDR == ""
	case "unalias":
		return macTunHost.MatchString(r.Host) && r.IP == "" && r.CIDR == ""
	default:
		return false
	}
}

func macHelperPeer(conn *net.UnixConn, uid, pid int) bool {
	raw, err := conn.SyscallConn()
	if err != nil {
		return false
	}
	matched := false
	err = raw.Control(func(fd uintptr) {
		cred, err := unix.GetsockoptXucred(int(fd), unix.SOL_LOCAL, unix.LOCAL_PEERCRED)
		if err != nil || int(cred.Uid) != uid {
			return
		}
		if pid != 0 {
			peerPID, err := unix.GetsockoptInt(int(fd), unix.SOL_LOCAL, unix.LOCAL_PEERPID)
			if err != nil || peerPID != pid {
				return
			}
		}
		matched = true
	})
	return err == nil && matched
}

// ServeMacHelper runs before core startup. It never opens the user's data
// directory and accepts only Gullix utun and hostname requests from its caller.
func ServeMacHelper(args []string) error {
	if len(args) != 3 || os.Geteuid() != 0 {
		return errors.New("macOS TUN helper requires system authorization")
	}
	uid, uidErr := strconv.Atoi(args[1])
	pid, pidErr := strconv.Atoi(args[2])
	if uidErr != nil || uid <= 0 || pidErr != nil || pid <= 1 {
		return errors.New("invalid macOS TUN helper caller")
	}
	conn, err := net.DialUnix("unix", nil, &net.UnixAddr{Name: args[0], Net: "unix"})
	if err != nil {
		return err
	}
	defer conn.Close()
	if !macHelperPeer(conn, uid, pid) {
		return errors.New("macOS TUN helper caller did not match")
	}
	return serveMacHelper(conn)
}

func serveMacHelper(conn *net.UnixConn) error {
	aliases := map[string]bool{}
	defer func() {
		for host := range aliases {
			_ = removeHost(host)
		}
	}()
	requests := bufio.NewScanner(conn)
	requests.Buffer(make([]byte, macHelperLineLimit), macHelperLineLimit)
	for requests.Scan() {
		var request macHelperRequest
		fd := -1
		var err error
		if json.Unmarshal(requests.Bytes(), &request) != nil || !request.valid() {
			err = errors.New("invalid Gullix TUN parameters")
		} else {
			switch request.Action {
			case "open":
				ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
				fd, err = openMacTun(ctx, request.IP, request.CIDR)
				cancel()
			case "alias":
				err = addHost(request.IP, request.Host)
				if err == nil {
					aliases[request.Host] = true
				}
			case "unalias":
				err = removeHost(request.Host)
				if err == nil {
					delete(aliases, request.Host)
				}
			}
		}
		_ = conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
		if err := macHelperReply(conn, fd, err); err != nil {
			return err
		}
	}
	return requests.Err()
}

func macHelperReply(conn *net.UnixConn, fd int, err error) error {
	if fd >= 0 {
		defer unix.Close(fd)
		_, _, err := conn.WriteMsgUnix([]byte{0}, unix.UnixRights(fd), nil)
		return err
	}
	if err != nil {
		// Use a bounded, single-line response for the caller's diagnostics.
		line, _ := json.Marshal(err.Error())
		if len(line) >= macHelperLineLimit {
			line = []byte(`"system network configuration failed"`)
		}
		_, err = fmt.Fprintf(conn, "\x01%s\n", line)
		return err
	}
	_, err = conn.Write([]byte{0})
	return err
}
