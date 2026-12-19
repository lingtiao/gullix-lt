package tui

import (
	"bytes"
	"context"
	"encoding/hex"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	pb "core/core_grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

type historyRow struct {
	Name  string    `json:"node_id"`
	Key   string    `json:"public_key"`
	State string    `json:"status"`
	Time  time.Time `json:"connect_time"`
}

type snapshot struct {
	at               time.Time
	view             *pb.GetViewInfoResponse
	config           *pb.AppConfigDTO
	peers            []*pb.InfoDTO
	published        []*pb.ForwardServerDTO
	forwards         []*pb.ForwardDTO
	blocked          map[string]string
	ipv6             bool
	history          []historyRow
	issues           []message
	routeStatus      *pb.RouteStatusResponse
	routeSettings    *pb.RouteSettings
	routeUnsupported bool
	routeProblem     message
}

func (c *control) snapshot(ctx context.Context, dir string) (*snapshot, error) {
	ctx, cancel := context.WithTimeout(ctx, rpcTimeout)
	defer cancel()
	view, err := c.GetViewInfo(ctx, &pb.NullRequest{})
	if err != nil {
		return nil, err
	}
	s := &snapshot{at: time.Now(), view: view}
	note := func(label message, err error) {
		if err != nil {
			s.issues = append(s.issues, tr("%s · %s", "%s · %s", label, rpcMessage(err)))
		}
	}
	peers, err := c.GetAllConnections(ctx, &pb.GetAllConnectionsRequest{})
	note(tr("设备", "Devices"), err)
	s.peers = peers.GetList()
	cfg, err := c.GetCoreConfig(ctx, &pb.GetCoreConfigRequest{})
	note(tr("核心配置", "Core configuration"), err)
	s.config = cfg.GetData()
	published, err := c.GetMyForwardServers(ctx, &pb.NullRequest{})
	note(tr("本机服务", "Local services"), err)
	s.published = published.GetList()
	forwards, err := c.GetOnForwardServers(ctx, &pb.GetOnForwardServersRequest{})
	note(tr("映射", "Mappings"), err)
	s.forwards = forwards.GetList()
	blacklist, err := c.GetPeerBlacklist(ctx, &pb.NullRequest{})
	note(tr("黑名单", "Blocklist"), err)
	s.blocked = blacklist.GetPeers()
	preferences, err := c.GetDiscoveryPreferences(ctx, &pb.NullRequest{})
	note(tr("IPv6 偏好", "IPv6 preference"), err)
	s.ipv6 = preferences.GetPreferIPv6()
	s.history, err = readHistory(dir, s.config.GetPublicKey(), s.config.GetWhitelist())
	note(tr("连接历史", "Connection history"), err)
	statusRoute, routeErr := c.GetRouteStatus(ctx, &pb.NullRequest{})
	if routeErr != nil {
		if status.Code(routeErr) == codes.Unimplemented {
			s.routeUnsupported = true
		} else {
			s.routeProblem = rpcMessage(routeErr)
		}
	} else {
		s.routeStatus = statusRoute
		s.routeSettings = statusRoute.GetSettings()
		if settings, settingsErr := c.GetRouteSettings(ctx, &pb.NullRequest{}); settingsErr == nil && settings != nil {
			s.routeSettings = settings
		} else if settingsErr != nil && status.Code(settingsErr) != codes.Unimplemented {
			s.routeProblem = rpcMessage(settingsErr)
		}
	}
	return s, nil
}

func validKey(key string) bool {
	_, err := hex.DecodeString(key)
	return len(key) == 64 && err == nil
}

func discoveryRole(label string) bool { return strings.HasPrefix(label, "@lighthouse:") }

func readHistory(dir, self string, trusted map[string]string) ([]historyRow, error) {
	f, err := os.Open(filepath.Join(dir, "tmp", "jetty_nat_history.jsonl"))
	if os.IsNotExist(err) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return nil, err
	}
	const maxBytes = 256 * 1024
	offset := max(0, info.Size()-maxBytes)
	if _, err := f.Seek(offset, io.SeekStart); err != nil {
		return nil, err
	}
	content, err := io.ReadAll(io.LimitReader(f, maxBytes))
	if err != nil {
		return nil, err
	}
	lines := bytes.Split(content, []byte{'\n'})
	if offset > 0 {
		lines = lines[1:]
	}
	seen := map[string]bool{self: true}
	var history []historyRow
	for _, line := range slices.Backward(lines) {
		var entry historyRow
		if json.Unmarshal(line, &entry) != nil || entry.State != "Online" || entry.Time.IsZero() || seen[entry.Key] {
			continue
		}
		label, allowed := trusted[entry.Key]
		if !allowed || discoveryRole(label) {
			continue
		}
		seen[entry.Key] = true
		history = append(history, entry)
		if len(history) == 100 {
			break
		}
	}
	return history, nil
}

var overviewCards = []string{"core", "network", "traffic", "peers", "services", "history", "activity"}

type cardSize struct {
	Width  string `json:"width"`
	Height string `json:"height"`
}

type preferences struct {
	Cards         []string            `json:"cards"`
	HiddenCards   map[string]bool     `json:"hiddenCards"`
	CardSizes     map[string]cardSize `json:"cardSizes"`
	Favorites     map[string]bool     `json:"favorites"`
	HiddenHistory map[string]bool     `json:"hiddenHistory"`
	Layout        string              `json:"layout"`
	Theme         string              `json:"theme"`
	Language      language            `json:"language"`
	AutoStart     bool                `json:"autoStart"`
	Discovery     *bool               `json:"discovery,omitempty"`
}

func loadPreferences(dir string, fallback language) (preferences, error) {
	if !fallback.supported() {
		fallback = chinese
	}
	p := preferences{Layout: "auto", Theme: "dark", Language: fallback}
	data, err := os.ReadFile(filepath.Join(dir, "config", "tui.json"))
	if err == nil {
		err = json.Unmarshal(data, &p)
	} else if os.IsNotExist(err) {
		err = nil
	}
	if !p.Language.supported() {
		p.Language = fallback
	}
	var cards []string
	for _, card := range append(p.Cards, overviewCards...) {
		if slices.Contains(overviewCards, card) && !slices.Contains(cards, card) {
			cards = append(cards, card)
		}
	}
	p.Cards = cards
	if p.CardSizes == nil {
		p.CardSizes = make(map[string]cardSize)
	}
	if p.HiddenCards == nil {
		p.HiddenCards = make(map[string]bool)
	}
	if p.Favorites == nil {
		p.Favorites = make(map[string]bool)
	}
	if p.HiddenHistory == nil {
		p.HiddenHistory = make(map[string]bool)
	}
	if err != nil {
		err = wrapMessage(err, "读取终端偏好失败: %s", "Could not read terminal preferences: %s")
	}
	return p, err
}

func (p preferences) save(dir string) error {
	data, err := json.MarshalIndent(p, "", "  ")
	if err != nil {
		return err
	}
	config := filepath.Join(dir, "config")
	if err := os.MkdirAll(config, 0700); err != nil {
		return err
	}
	temp, err := os.CreateTemp(config, ".tui-*")
	if err != nil {
		return err
	}
	defer os.Remove(temp.Name())
	_, err = temp.Write(data)
	if err == nil {
		err = temp.Sync()
	}
	closeErr := temp.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(temp.Name(), filepath.Join(config, "tui.json"))
}

func (p preferences) automaticDiscovery(dir string) bool {
	if p.Discovery != nil {
		return *p.Discovery
	}
	_, err := os.Stat(filepath.Join(dir, "config", "account.json"))
	return err == nil
}
