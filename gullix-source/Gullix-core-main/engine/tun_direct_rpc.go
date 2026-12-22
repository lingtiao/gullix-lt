package engine

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"core/core_grpc"
	JettyNat "core/jetty_nat"
	"core/tun"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

const tunDirectNotice = "本页仅反映本机防火墙规则与监听状态，不代表对端已验证可达。已发布的服务用于未开启 TUN 或显式服务级授权的场景；开启 TUN 后，服务必须监听 0.0.0.0 或 TUN 地址，并由防火墙放行入站，仅监听 127.0.0.1 的服务无法通过 TUN 到达。"

// tunDirectManagerPeers reads active TUN peers from the manager. It is a
// package variable so engine tests can inject peer snapshots without a live
// datapath.
var tunDirectManagerPeers = func(m *JettyNat.NatInfoManager) []JettyNat.TunPeerStatus {
	if m == nil {
		return nil
	}
	return m.TunPeers()
}

func (s *CoreGrpcServer) tunDirectContext() ([]JettyNat.TunPeerStatus, bool) {
	if s == nil || s.coreMgr == nil {
		return nil, false
	}
	tunEnabled := false
	if cfg := s.coreMgr.GetConfig(); cfg != nil {
		tunEnabled = cfg.TunEnabled()
	}
	return tunDirectManagerPeers(s.coreMgr), tunEnabled
}

// GetTunDirectStatus reports local Windows TUN direct-access diagnostics.
func (s *CoreGrpcServer) GetTunDirectStatus(_ context.Context, _ *core_grpc.NullRequest) (*core_grpc.TunDirectStatusResponse, error) {
	peers, tunEnabled := s.tunDirectContext()
	diag := tun.TunDirectDiagnose(len(peers) > 0)
	return buildTunDirectStatusResponse(diag, peers, tunEnabled), nil
}

// RepairTunDirect repairs product-owned rules and optionally disables
// explicitly confirmed user Block conflicts.
func (s *CoreGrpcServer) RepairTunDirect(_ context.Context, r *core_grpc.RepairTunDirectRequest) (*core_grpc.RepairTunDirectResponse, error) {
	var names []string
	confirm := false
	if r != nil {
		names = r.GetDisableBlockRuleNames()
		confirm = r.GetConfirmDisableBlockConflicts()
	}
	result, err := tun.RepairTunDirect(names, confirm)
	if err != nil {
		switch {
		case errors.Is(err, tun.ErrTunDirectUnsupported):
			return nil, status.Error(codes.FailedPrecondition, err.Error())
		case errors.Is(err, tun.ErrTunDirectInvalid):
			return nil, status.Error(codes.InvalidArgument, err.Error())
		default:
			return nil, status.Error(codes.Internal, err.Error())
		}
	}
	peers, tunEnabled := s.tunDirectContext()
	statusResp := buildTunDirectStatusResponse(result.Diagnostics, peers, tunEnabled)
	success := statusResp.GetRuleState() == "active" || statusResp.GetRuleState() == "inactive"
	return &core_grpc.RepairTunDirectResponse{
		Success:            success,
		Message:            tunDirectRepairMessage(statusResp.GetRuleState(), statusResp.GetRuleDetail(), result.DisabledBlockRules),
		Status:             statusResp,
		DisabledBlockRules: result.DisabledBlockRules,
	}, nil
}

func tunDirectRepairMessage(ruleState, ruleDetail string, disabled []string) string {
	parts := make([]string, 0, 2)
	if len(disabled) > 0 {
		parts = append(parts, fmt.Sprintf("已禁用 %d 条阻止规则", len(disabled)))
	}
	switch ruleState {
	case "active":
		parts = append(parts, "入站允许规则已应用")
	case "inactive":
		parts = append(parts, "TUN 未开启，已清理残留规则")
	case "stale":
		parts = append(parts, "TUN 未开启，仍检测到残留的入站允许规则")
	case "degraded":
		parts = append(parts, "入站允许规则未完全生效")
	case "error":
		parts = append(parts, "入站允许规则修复失败："+ruleDetail)
	case "unsupported":
		parts = append(parts, "当前平台不支持自动配置 TUN 直连规则")
	default:
		parts = append(parts, "TUN 直连状态已刷新")
	}
	return strings.Join(parts, "；")
}

func buildTunDirectStatusResponse(diag tun.TunDirectDiagnostics, peers []JettyNat.TunPeerStatus, tunEnabled bool) *core_grpc.TunDirectStatusResponse {
	composed := tun.ComposeTunDirectStatus(diag, len(peers), tunEnabled)
	resp := &core_grpc.TunDirectStatusResponse{
		Platform:       diag.Platform,
		Supported:      diag.Supported,
		TunEnabled:     tunEnabled,
		RuleState:      composed.RuleState,
		RuleDetail:     composed.RuleDetail,
		State:          composed.State,
		Summary:        composed.Summary,
		CheckedAt:      time.Now().UTC().Format(time.RFC3339),
		RemoteVerified: false,
		Notice:         tunDirectNotice,
	}
	for _, peer := range peers {
		resp.Peers = append(resp.Peers, &core_grpc.TunDirectPeer{
			PeerName:  peer.PeerName,
			Interface: peer.Interface,
			LocalIP:   peer.LocalIP,
			RemoteIP:  peer.RemoteIP,
			CIDR:      peer.CIDR,
			Active:    peer.Active,
		})
	}
	for _, rule := range diag.Rules {
		resp.Rules = append(resp.Rules, &core_grpc.TunDirectRuleStatus{
			Name:          rule.Name,
			DisplayName:   rule.DisplayName,
			Protocol:      rule.Protocol,
			LocalPort:     rule.LocalPort,
			RemoteAddress: rule.RemoteAddress,
			State:         rule.State,
			Detail:        rule.Detail,
			Exists:        rule.Exists,
			Enabled:       rule.Enabled,
			Matches:       rule.Matches,
		})
	}
	for _, conflict := range diag.BlockConflicts {
		resp.BlockConflicts = append(resp.BlockConflicts, &core_grpc.TunDirectBlockConflict{
			Name:          conflict.Name,
			DisplayName:   conflict.DisplayName,
			Program:       conflict.Program,
			Protocol:      conflict.Protocol,
			LocalPort:     conflict.LocalPort,
			RemoteAddress: conflict.RemoteAddress,
			Profile:       conflict.Profile,
			Enabled:       conflict.Enabled,
			Detail:        conflict.Detail,
		})
	}
	for _, listener := range diag.LoopbackListeners {
		resp.LoopbackListeners = append(resp.LoopbackListeners, tunDirectListenerProto(listener))
	}
	for _, listener := range diag.ExposedListeners {
		resp.ExposedListeners = append(resp.ExposedListeners, tunDirectListenerProto(listener))
	}
	return resp
}

func tunDirectListenerProto(listener tun.TunDirectListener) *core_grpc.TunDirectListener {
	return &core_grpc.TunDirectListener{
		Protocol:     listener.Protocol,
		Address:      listener.Address,
		Port:         listener.Port,
		ProcessName:  listener.ProcessName,
		ProcessID:    listener.ProcessID,
		LoopbackOnly: listener.LoopbackOnly,
	}
}
