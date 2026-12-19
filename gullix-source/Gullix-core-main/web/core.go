package web

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	pb "core/core_grpc"
	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/proto"
	"gopkg.in/ini.v1"
)

// CoreVersion describes the running core binary.
type CoreVersion struct {
	Version  string `json:"version"`
	Commit   string `json:"commit"`
	Date     string `json:"date"`
	Go       string `json:"go"`
	Platform string `json:"platform"`
	Dirty    bool   `json:"dirty"`
}

// CoreConfig is the browser-safe subset of the core configuration. It omits
// PassKey, PrivateKey and any other credential material.
type CoreConfig struct {
	Name          string            `json:"name"`
	PublicKey     string            `json:"publicKey"`
	ListenPort    string            `json:"listenPort"`
	TunOn         bool              `json:"tunOn"`
	ForwardOn     bool              `json:"forwardOn"`
	WhiteListMode bool              `json:"whiteListMode"`
	AutoForward   bool              `json:"autoForward"`
	Whitelist     map[string]string `json:"whitelist"`
}

// CoreInfo mirrors InfoDTO safe fields.
type CoreInfo struct {
	Name           string `json:"name"`
	Status         string `json:"status"`
	MasterName     string `json:"masterName"`
	Addr           string `json:"addr"`
	TunAddr        string `json:"tunAddr"`
	ConnectTime    string `json:"connectTime"`
	ActiveTime     string `json:"activeTime"`
	ForwardNum     int32  `json:"forwardNum"`
	PublicKey      string `json:"publicKey"`
	Delay          string `json:"delay"`
	RelayPublicKey string `json:"relayPublicKey"`
}

type CoreForwardServer struct {
	Name   string `json:"name"`
	LAddr  string `json:"laddr"`
	Proto  string `json:"proto"`
	Notice string `json:"notice"`
}

type CoreForward struct {
	Name            string `json:"name"`
	Notice          string `json:"notice"`
	Master          bool   `json:"master"`
	TargetName      string `json:"targetName"`
	LAddr           string `json:"laddr"`
	RAddr           string `json:"raddr"`
	Proto           string `json:"proto"`
	TargetPublicKey string `json:"targetPublicKey"`
}

type CoreNetworkDiagnostic struct {
	State      string `json:"state"`
	Reachable  bool   `json:"reachable"`
	MappedAddr string `json:"mappedAddr"`
	Mapping    string `json:"mapping"`
	Filtering  string `json:"filtering"`
	Server     string `json:"server"`
	CheckedAt  string `json:"checkedAt"`
	Detail     string `json:"detail"`
	Scope      string `json:"scope"`
}

type CoreViewInfo struct {
	ConnectionNum                 int32                 `json:"connectionNum"`
	OnForwardNum                  int32                 `json:"onForwardNum"`
	Network                       string                `json:"network"`
	NetworkDiagnostic             CoreNetworkDiagnostic `json:"networkDiagnostic"`
	SupportsPinnedAddressFallback bool                  `json:"supportsPinnedAddressFallback"`
}

type CorePermissionGrant struct {
	Capability string `json:"capability"`
	Network    string `json:"network"`
	Protocol   string `json:"protocol"`
	PortStart  uint32 `json:"portStart"`
	PortEnd    uint32 `json:"portEnd"`
}

type CoreAdvertisedRoute struct {
	Network    string `json:"network"`
	Authorized bool   `json:"authorized"`
	Installed  bool   `json:"installed"`
	State      string `json:"state"`
	Detail     string `json:"detail"`
}

type CorePeerPermissionDetails struct {
	Grants      []CorePermissionGrant `json:"grants"`
	Routes      []CoreAdvertisedRoute `json:"routes"`
	AccountPeer bool                  `json:"accountPeer"`
}

type CoreRouteSettings struct {
	SharedLANs []string `json:"sharedLans"`
	AutoRoute  bool     `json:"autoRoute"`
}

type CoreRouteStatusEntry struct {
	PublicKey  string `json:"publicKey"`
	PeerName   string `json:"peerName"`
	Network    string `json:"network"`
	GatewayIP  string `json:"gatewayIp"`
	Interface  string `json:"interface"`
	Authorized bool   `json:"authorized"`
	Installed  bool   `json:"installed"`
	State      string `json:"state"`
	Detail     string `json:"detail"`
	UpdatedAt  string `json:"updatedAt"`
}

type CoreRouteStatus struct {
	Settings     CoreRouteSettings      `json:"settings"`
	Routes       []CoreRouteStatusEntry `json:"routes"`
	TunActive    bool                   `json:"tunActive"`
	TunInterface string                 `json:"tunInterface"`
	TunLocalIP   string                 `json:"tunLocalIp"`
}

type CorePermissionRequest struct {
	PublicKey  string `json:"publicKey"`
	Capability string `json:"capability"`
	Network    string `json:"network"`
	Protocol   string `json:"protocol"`
	PortStart  uint32 `json:"portStart"`
	PortEnd    uint32 `json:"portEnd"`
	Remove     bool   `json:"remove"`
}

// CoreClient is the browser-facing safe abstraction over the local core's
// TLS gRPC API.
type CoreClient interface {
	Ping(context.Context) error
	Version(context.Context) (CoreVersion, error)
	Config(context.Context) (CoreConfig, error)
	View(context.Context) (CoreViewInfo, error)
	SetTun(context.Context, bool) (string, error)
	Connections(context.Context) ([]CoreInfo, error)
	OnForwards(context.Context) ([]CoreForward, error)
	MyForwards(context.Context) ([]CoreForwardServer, error)
	GetForwardBlockedAddresses(context.Context) ([]string, error)
	SetForwardBlockedAddresses(context.Context, []string) error
	PeerBlacklist(context.Context) (map[string]string, error)
	SetPeerBlock(context.Context, string, string, bool, bool) error
	TrustPeer(context.Context, string, string, bool) error
	Connect(context.Context, string, string, string) error
	Disconnect(context.Context, string) error
	Remove(context.Context, string) error
	Reconnect(context.Context, string) error
	GetPeerPermissions(context.Context, string) ([]CorePermissionGrant, error)
	GetPeerPermissionDetails(context.Context, string) (CorePeerPermissionDetails, error)
	SetPeerPermission(context.Context, CorePermissionRequest) error
	GetRouteSettings(context.Context) (CoreRouteSettings, error)
	SetRouteSettings(context.Context, CoreRouteSettings) error
	GetRouteStatus(context.Context) (CoreRouteStatus, error)
	SetNewForward(context.Context, string, string, []string, string) error
	DeleteForward(context.Context, string) error
	OpenForward(context.Context, string, string, string) error
	StopForward(context.Context, string, string) error
	CloseCore(context.Context) error
}

type coreIdentity struct {
	name      string
	publicKey string
	address   string
	passKey   string
}

// PublicIdentity is the non-secret identity information from config/core.ini.
type PublicIdentity struct {
	Name      string `json:"name"`
	PublicKey string `json:"publicKey"`
}

func validateControlAddress(address string) error {
	host, portText, err := net.SplitHostPort(address)
	if err != nil {
		return errors.New("控制接口地址格式无效")
	}
	port, portErr := strconv.Atoi(portText)
	if portErr != nil || port < 1 || port > 65535 {
		return errors.New("控制接口端口无效")
	}
	if !strings.EqualFold(host, "localhost") {
		ip := net.ParseIP(host)
		if ip == nil || !ip.IsLoopback() {
			return errors.New("核心控制接口必须是本机回环地址")
		}
	}
	return nil
}

// ControlAddress resolves the configured loopback control address, applying an
// optional explicit override.
func ControlAddress(dataDir, override string) (string, error) {
	if override != "" {
		if err := validateControlAddress(override); err != nil {
			return "", err
		}
		return override, nil
	}
	cfg, err := ini.Load(filepath.Join(dataDir, "config", "core.ini"))
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return "", errors.New("数据目录尚未初始化（缺少 config/core.ini）")
		}
		return "", errors.New("无法读取 config/core.ini，请检查文件格式")
	}
	addr := strings.TrimSpace(cfg.Section("CommonConfig").Key("CoreGRPCAddr").MustString("127.0.0.1:9000"))
	if err := validateControlAddress(addr); err != nil {
		return "", err
	}
	return addr, nil
}

func readCoreIdentity(dataDir string) (coreIdentity, error) {
	cfg, err := ini.Load(filepath.Join(dataDir, "config", "core.ini"))
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return coreIdentity{}, errors.New("数据目录尚未初始化（缺少 config/core.ini）")
		}
		// INI parse errors may quote a line containing key material.
		return coreIdentity{}, errors.New("无法读取 config/core.ini，请检查文件格式")
	}
	common, keys := cfg.Section("CommonConfig"), cfg.Section("KeyConfig")
	id := coreIdentity{
		name:      common.Key("name").String(),
		publicKey: strings.ToLower(strings.TrimSpace(keys.Key("PublicKey").String())),
		address:   strings.TrimSpace(common.Key("CoreGRPCAddr").MustString("127.0.0.1:9000")),
		passKey:   keys.Key("PassKey").String(),
	}
	if err := validateControlAddress(id.address); err != nil {
		return coreIdentity{}, err
	}
	if id.passKey == "" {
		return coreIdentity{}, errors.New("本机控制密钥无效")
	}
	return id, nil
}

// ReadPublicIdentity returns only the device name and public key for offline
// display. It never returns PassKey or PrivateKey.
func ReadPublicIdentity(dataDir string) (PublicIdentity, error) {
	cfg, err := ini.Load(filepath.Join(dataDir, "config", "core.ini"))
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return PublicIdentity{}, errors.New("数据目录尚未初始化")
		}
		return PublicIdentity{}, errors.New("无法读取 config/core.ini")
	}
	return PublicIdentity{
		Name:      cfg.Section("CommonConfig").Key("name").String(),
		PublicKey: strings.ToLower(strings.TrimSpace(cfg.Section("KeyConfig").Key("PublicKey").String())),
	}, nil
}

func readCoreConfigSafe(dataDir string) (CoreConfig, error) {
	cfg, err := ini.Load(filepath.Join(dataDir, "config", "core.ini"))
	if err != nil {
		return CoreConfig{}, errors.New("无法读取 config/core.ini")
	}
	common, tunSection, forward := cfg.Section("CommonConfig"), cfg.Section("TunConfig"), cfg.Section("ForwardConfig")
	return CoreConfig{
		Name:          common.Key("name").String(),
		PublicKey:     strings.ToLower(strings.TrimSpace(cfg.Section("KeyConfig").Key("PublicKey").String())),
		ListenPort:    common.Key("listenPort").String(),
		TunOn:         tunSection.Key("On").MustBool(false),
		ForwardOn:     forward.Key("On").MustBool(false),
		WhiteListMode: common.Key("WhiteListMode").MustBool(true),
		AutoForward:   tunSection.Key("AutoForward").MustBool(false),
	}, nil
}

type localAuth string

func (key localAuth) GetRequestMetadata(context.Context, ...string) (map[string]string, error) {
	return map[string]string{"x-gullix-key": string(key)}, nil
}
func (localAuth) RequireTransportSecurity() bool { return true }

type GRPCCore struct {
	dataDir      string
	addrOverride string
}

func NewGRPCCore(dataDir, addrOverride string) *GRPCCore {
	return &GRPCCore{dataDir: dataDir, addrOverride: addrOverride}
}

func (g *GRPCCore) client() (pb.CoreEngineClient, func(), error) {
	id, err := readCoreIdentity(g.dataDir)
	if err != nil {
		return nil, nil, err
	}
	address := id.address
	if g.addrOverride != "" {
		if err := validateControlAddress(g.addrOverride); err != nil {
			return nil, nil, err
		}
		address = g.addrOverride
	}
	cert, err := os.ReadFile(filepath.Join(g.dataDir, "config", "control-cert.pem"))
	if err != nil {
		return nil, nil, errors.New("核心未运行或控制证书不可读")
	}
	roots := x509.NewCertPool()
	if !roots.AppendCertsFromPEM(cert) {
		return nil, nil, errors.New("本机控制证书格式无效")
	}
	conn, err := grpc.NewClient("passthrough:///"+address, grpc.WithNoProxy(),
		grpc.WithTransportCredentials(credentials.NewTLS(&tls.Config{
			RootCAs: roots, ServerName: "localhost", MinVersion: tls.VersionTLS12,
		})), grpc.WithPerRPCCredentials(localAuth(id.passKey)))
	if err != nil {
		return nil, nil, errors.New("无法创建核心控制连接")
	}
	return pb.NewCoreEngineClient(conn), func() { _ = conn.Close() }, nil
}

func translateCoreError(err error) error {
	if err == nil {
		return nil
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return errors.New("核心响应超时")
	}
	if errors.Is(err, context.Canceled) {
		return errors.New("请求已取消")
	}
	if st, ok := status.FromError(err); ok {
		msg := strings.TrimSpace(st.Message())
		switch st.Code() {
		case codes.Unavailable:
			if strings.Contains(msg, "核心管理器") {
				return errors.New(msg)
			}
			return errors.New("核心未运行、正在启动或无法连接")
		case codes.DeadlineExceeded:
			return errors.New("核心响应超时")
		}
		if msg != "" {
			return errors.New(msg)
		}
	}
	return errors.New("核心调用失败")
}

func callCore[T any](ctx context.Context, g *GRPCCore, timeout time.Duration, fn func(context.Context, pb.CoreEngineClient) (T, error)) (T, error) {
	var zero T
	callCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	client, closeFn, err := g.client()
	if err != nil {
		return zero, err
	}
	defer closeFn()
	out, err := fn(callCtx, client)
	if err != nil {
		return zero, translateCoreError(err)
	}
	return out, nil
}

func baseResponse(resp *pb.BaseResponse, err error) (string, error) {
	if err != nil {
		return "", err
	}
	if resp == nil {
		return "", errors.New("核心未返回结果")
	}
	if !resp.GetSuccess() {
		if msg := strings.TrimSpace(resp.GetMessage()); msg != "" {
			return "", errors.New(msg)
		}
		return "", errors.New("核心拒绝操作")
	}
	return strings.TrimSpace(resp.GetMessage()), nil
}

func (g *GRPCCore) Ping(ctx context.Context) error {
	callCtx, cancel := context.WithTimeout(ctx, 1200*time.Millisecond)
	defer cancel()
	client, closeFn, err := g.client()
	if err != nil {
		return err
	}
	defer closeFn()
	_, err = client.GetViewInfo(callCtx, &pb.NullRequest{}, grpc.WaitForReady(false))
	if err != nil {
		return translateCoreError(err)
	}
	return nil
}

func (g *GRPCCore) Version(ctx context.Context) (CoreVersion, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetVersionResponse, error) {
		return cl.GetVersion(c, &pb.NullRequest{})
	})
	if err != nil {
		return CoreVersion{}, err
	}
	return CoreVersion{Version: resp.GetVersion(), Commit: resp.GetCommit(), Date: resp.GetDate(), Go: resp.GetGo(), Platform: resp.GetPlatform(), Dirty: resp.GetDirty()}, nil
}

func (g *GRPCCore) Config(ctx context.Context) (CoreConfig, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetCoreConfigResponse, error) {
		return cl.GetCoreConfig(c, &pb.GetCoreConfigRequest{})
	})
	if err != nil {
		return CoreConfig{}, err
	}
	if resp.GetData() == nil {
		return CoreConfig{}, errors.New("核心未返回配置")
	}
	data := resp.GetData()
	whitelist := make(map[string]string, len(data.GetWhitelist()))
	for key, value := range data.GetWhitelist() {
		whitelist[key] = value
	}
	return CoreConfig{
		Name:          data.GetName(),
		PublicKey:     data.GetPublicKey(),
		ListenPort:    data.GetListenPort(),
		TunOn:         data.GetTunOn(),
		ForwardOn:     data.GetForwardOn(),
		WhiteListMode: data.GetWhiteListMode(),
		AutoForward:   data.GetAutoForward(),
		Whitelist:     whitelist,
	}, nil
}

func (g *GRPCCore) View(ctx context.Context) (CoreViewInfo, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetViewInfoResponse, error) {
		return cl.GetViewInfo(c, &pb.NullRequest{})
	})
	if err != nil {
		return CoreViewInfo{}, err
	}
	diag := resp.GetNetworkDiagnostic()
	if diag == nil {
		diag = &pb.NetworkDiagnosticDTO{}
	}
	return CoreViewInfo{
		ConnectionNum: resp.GetConnectionNum(),
		OnForwardNum:  resp.GetOnForwardNum(),
		Network:       resp.GetNetwork(),
		NetworkDiagnostic: CoreNetworkDiagnostic{
			State: diag.GetState(), Reachable: diag.GetReachable(), MappedAddr: diag.GetMappedAddr(),
			Mapping: diag.GetMapping(), Filtering: diag.GetFiltering(), Server: diag.GetServer(),
			CheckedAt: diag.GetCheckedAt(), Detail: diag.GetDetail(), Scope: diag.GetScope(),
		},
		SupportsPinnedAddressFallback: resp.GetSupportsPinnedAddressFallback(),
	}, nil
}

func (g *GRPCCore) SetTun(ctx context.Context, enabled bool) (string, error) {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetCoreConfigResponse, error) {
		return cl.GetCoreConfig(c, &pb.GetCoreConfigRequest{})
	})
	if err != nil {
		return "", err
	}
	if resp.GetData() == nil {
		return "", errors.New("核心未返回配置")
	}
	candidate := proto.Clone(resp.GetData()).(*pb.AppConfigDTO)
	candidate.TunOn = enabled
	update, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.UpdateConfig(c, &pb.UpdateConfigRequest{Data: candidate})
	})
	if err != nil {
		return "", err
	}
	msg, err := baseResponse(update, nil)
	if err != nil {
		return "", err
	}
	if msg == "" {
		msg = "TUN 开关已更新"
	}
	return msg, nil
}

func (g *GRPCCore) Connections(ctx context.Context) ([]CoreInfo, error) {
	resp, err := callCore(ctx, g, 6*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetAllConnectionsResponse, error) {
		return cl.GetAllConnections(c, &pb.GetAllConnectionsRequest{IncludeDiscoveryPresence: false})
	})
	if err != nil {
		return nil, err
	}
	out := make([]CoreInfo, 0, len(resp.GetList()))
	for _, d := range resp.GetList() {
		out = append(out, CoreInfo{
			Name: d.GetName(), Status: d.GetStatus(), MasterName: d.GetMasterName(), Addr: d.GetAddr(),
			TunAddr: d.GetTunAddr(), ConnectTime: d.GetConnectTime(), ActiveTime: d.GetActiveTime(),
			ForwardNum: d.GetForwardNum(), PublicKey: d.GetPublicKey(), Delay: d.GetDelay(), RelayPublicKey: d.GetRelayPublicKey(),
		})
	}
	return out, nil
}

func (g *GRPCCore) OnForwards(ctx context.Context) ([]CoreForward, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetOnForwardServersResponse, error) {
		return cl.GetOnForwardServers(c, &pb.GetOnForwardServersRequest{})
	})
	if err != nil {
		return nil, err
	}
	out := make([]CoreForward, 0, len(resp.GetList()))
	for _, f := range resp.GetList() {
		out = append(out, CoreForward{
			Name: f.GetName(), Notice: f.GetNotice(), Master: f.GetMaster(), TargetName: f.GetTargetName(),
			LAddr: f.GetLAddr(), RAddr: f.GetRAddr(), Proto: f.GetProto(), TargetPublicKey: f.GetTargetPublicKey(),
		})
	}
	return out, nil
}

func (g *GRPCCore) MyForwards(ctx context.Context) ([]CoreForwardServer, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetInfoForwardsResponse, error) {
		return cl.GetMyForwardServers(c, &pb.NullRequest{})
	})
	if err != nil {
		return nil, err
	}
	out := make([]CoreForwardServer, 0, len(resp.GetList()))
	for _, f := range resp.GetList() {
		out = append(out, CoreForwardServer{Name: f.GetName(), LAddr: f.GetLAddr(), Proto: f.GetProto(), Notice: f.GetNotice()})
	}
	return out, nil
}

func (g *GRPCCore) GetForwardBlockedAddresses(ctx context.Context) ([]string, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.ForwardBlockedAddresses, error) {
		return cl.GetForwardBlockedAddresses(c, &pb.NullRequest{})
	})
	if err != nil {
		return nil, err
	}
	out := append([]string(nil), resp.GetAddresses()...)
	return out, nil
}

func (g *GRPCCore) SetForwardBlockedAddresses(ctx context.Context, addresses []string) error {
	resp, err := callCore(ctx, g, 6*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.SetForwardBlockedAddresses(c, &pb.ForwardBlockedAddresses{Addresses: addresses})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) PeerBlacklist(ctx context.Context) (map[string]string, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.PeerBlacklist, error) {
		return cl.GetPeerBlacklist(c, &pb.NullRequest{})
	})
	if err != nil {
		return nil, err
	}
	out := make(map[string]string, len(resp.GetPeers()))
	for key, label := range resp.GetPeers() {
		out[key] = label
	}
	return out, nil
}

func (g *GRPCCore) SetPeerBlock(ctx context.Context, key, label string, remove, temporary bool) error {
	resp, err := callCore(ctx, g, 6*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.SetPeerBlock(c, &pb.SetPeerBlockRequest{PublicKey: key, Label: label, Remove: remove, Temporary: temporary})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) TrustPeer(ctx context.Context, key, label string, remove bool) error {
	resp, err := callCore(ctx, g, 6*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.TrustPeer(c, &pb.TrustPeerRequest{PublicKey: key, Label: label, Remove: remove})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) Connect(ctx context.Context, target, expectedKey, discoveryKey string) error {
	resp, err := callCore(ctx, g, 90*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.Connect(c, &pb.ConnectRequest{Target: target, ExpectedPeerKey: expectedKey, DiscoveryPublicKey: discoveryKey})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) Disconnect(ctx context.Context, name string) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.DisconnectInfoByName(c, &pb.GetInfoByNameRequest{Name: name})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) Remove(ctx context.Context, name string) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.RemoveInfoByName(c, &pb.GetInfoByNameRequest{Name: name})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) Reconnect(ctx context.Context, name string) error {
	resp, err := callCore(ctx, g, 90*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.ReconnectInfoByName(c, &pb.GetInfoByNameRequest{Name: name})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) GetPeerPermissions(ctx context.Context, key string) ([]CorePermissionGrant, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetPeerPermissionsResponse, error) {
		return cl.GetPeerPermissions(c, &pb.GetPeerPermissionsRequest{PublicKey: key})
	})
	if err != nil {
		return nil, err
	}
	out := make([]CorePermissionGrant, 0, len(resp.GetGrants()))
	for _, grant := range resp.GetGrants() {
		out = append(out, CorePermissionGrant{Capability: grant.GetCapability(), Network: grant.GetNetwork(), Protocol: grant.GetProtocol(), PortStart: grant.GetPortStart(), PortEnd: grant.GetPortEnd()})
	}
	return out, nil
}

func (g *GRPCCore) GetPeerPermissionDetails(ctx context.Context, key string) (CorePeerPermissionDetails, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.GetPeerPermissionsResponse, error) {
		return cl.GetPeerPermissions(c, &pb.GetPeerPermissionsRequest{PublicKey: key})
	})
	if err != nil {
		return CorePeerPermissionDetails{}, err
	}
	out := CorePeerPermissionDetails{AccountPeer: resp.GetAccountPeer()}
	for _, grant := range resp.GetGrants() {
		out.Grants = append(out.Grants, CorePermissionGrant{Capability: grant.GetCapability(), Network: grant.GetNetwork(), Protocol: grant.GetProtocol(), PortStart: grant.GetPortStart(), PortEnd: grant.GetPortEnd()})
	}
	for _, route := range resp.GetRoutes() {
		out.Routes = append(out.Routes, CoreAdvertisedRoute{Network: route.GetNetwork(), Authorized: route.GetAuthorized(), Installed: route.GetInstalled(), State: route.GetState(), Detail: route.GetDetail()})
	}
	return out, nil
}

func (g *GRPCCore) GetRouteSettings(ctx context.Context) (CoreRouteSettings, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.RouteSettings, error) {
		return cl.GetRouteSettings(c, &pb.NullRequest{})
	})
	if err != nil {
		return CoreRouteSettings{}, err
	}
	return CoreRouteSettings{SharedLANs: append([]string(nil), resp.GetSharedLANs()...), AutoRoute: resp.GetAutoRoute()}, nil
}

func (g *GRPCCore) SetRouteSettings(ctx context.Context, settings CoreRouteSettings) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.SetRouteSettings(c, &pb.RouteSettings{SharedLANs: settings.SharedLANs, AutoRoute: settings.AutoRoute})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) GetRouteStatus(ctx context.Context) (CoreRouteStatus, error) {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.RouteStatusResponse, error) {
		return cl.GetRouteStatus(c, &pb.NullRequest{})
	})
	if err != nil {
		return CoreRouteStatus{}, err
	}
	status := CoreRouteStatus{
		TunActive:    resp.GetTunActive(),
		TunInterface: resp.GetTunInterface(),
		TunLocalIP:   resp.GetTunLocalIP(),
	}
	if s := resp.GetSettings(); s != nil {
		status.Settings = CoreRouteSettings{SharedLANs: append([]string(nil), s.GetSharedLANs()...), AutoRoute: s.GetAutoRoute()}
	}
	for _, route := range resp.GetRoutes() {
		status.Routes = append(status.Routes, CoreRouteStatusEntry{
			PublicKey: route.GetPublicKey(), PeerName: route.GetPeerName(), Network: route.GetNetwork(),
			GatewayIP: route.GetGatewayIP(), Interface: route.GetInterface(), Authorized: route.GetAuthorized(),
			Installed: route.GetInstalled(), State: route.GetState(), Detail: route.GetDetail(), UpdatedAt: route.GetUpdatedAt(),
		})
	}
	return status, nil
}

func (g *GRPCCore) SetPeerPermission(ctx context.Context, req CorePermissionRequest) error {
	resp, err := callCore(ctx, g, 6*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.SetPeerPermission(c, &pb.SetPeerPermissionRequest{
			PublicKey: req.PublicKey, Capability: req.Capability, Network: req.Network, Protocol: req.Protocol,
			PortStart: req.PortStart, PortEnd: req.PortEnd, Remove: req.Remove,
		})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) SetNewForward(ctx context.Context, ip, proto string, ports []string, notice string) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.SetNewForward(c, &pb.SetNewForwardRequest{IP: ip, Proto: proto, Ports: ports, Notice: notice})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) DeleteForward(ctx context.Context, name string) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.DeleteForward(c, &pb.DeleteForwardServerRequest{ForwardName: []string{name}})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) OpenForward(ctx context.Context, target, forward, listen string) error {
	resp, err := callCore(ctx, g, 10*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.OpenForward(c, &pb.OpenForwardRequest{TargetName: target, ForwardName: forward, ListenAddr: listen})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) StopForward(ctx context.Context, info, forward string) error {
	resp, err := callCore(ctx, g, 8*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.StopOnForwardServer(c, &pb.StopOnForwardServerRequest{InfoName: info, ForwardName: forward})
	})
	_, err = baseResponse(resp, err)
	return err
}

func (g *GRPCCore) CloseCore(ctx context.Context) error {
	resp, err := callCore(ctx, g, 5*time.Second, func(c context.Context, cl pb.CoreEngineClient) (*pb.BaseResponse, error) {
		return cl.CloseCore(c, &pb.GetAllConnectionsRequest{})
	})
	_, err = baseResponse(resp, err)
	return err
}
