package web

import (
	"net/http"
	"os"
	"os/exec"
	"regexp"
	"strings"
)

var openWrtGatewayConfPath = "/etc/gullix/gateway.conf"
var openWrtGatewaySyncPath = "/usr/sbin/gullix-gateway-sync"
var openWrtGatewaySyncRunner = func(path string) error {
	return exec.Command(path, "--from-conf", "--no-restart").Run()
}
var gatewayConfLanCidrPattern = regexp.MustCompile("(?m)^LAN_CIDR='[^']*'")
var gatewayConfLanCidrsPattern = regexp.MustCompile("(?m)^LAN_CIDRS='[^']*'")

func (s *Server) handleGetRoutes(w http.ResponseWriter, r *http.Request) {
	status, err := s.core.GetRouteStatus(r.Context())
	if err != nil {
		writeCoreError(w, err)
		return
	}
	apiOK(w, map[string]any{
		"settings":     status.Settings,
		"routes":       status.Routes,
		"tunActive":    status.TunActive,
		"tunInterface": status.TunInterface,
		"tunLocalIp":   status.TunLocalIP,
	})
}

func (s *Server) handleSetRouteSettings(w http.ResponseWriter, r *http.Request) {
	var body struct {
		SharedLANs []string `json:"sharedLans"`
		AutoRoute  *bool    `json:"autoRoute"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.AutoRoute == nil {
		apiError(w, http.StatusBadRequest, "缺少 autoRoute 字段")
		return
	}
	settings := CoreRouteSettings{SharedLANs: body.SharedLANs, AutoRoute: *body.AutoRoute}
	if err := s.core.SetRouteSettings(r.Context(), settings); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "routes.settings", "gateway-routes", "success", "共享网段/自动路由设置已更新")
	synced, warning := syncOpenWrtGatewayConf(settings.SharedLANs)
	status, err := s.core.GetRouteStatus(r.Context())
	if err != nil {
		writeCoreError(w, err)
		return
	}
	response := map[string]any{
		"message":      "路由设置已保存并生效",
		"settings":     status.Settings,
		"routes":       status.Routes,
		"tunActive":    status.TunActive,
		"tunInterface": status.TunInterface,
		"tunLocalIp":   status.TunLocalIP,
	}
	if synced {
		response["gatewayConfSynced"] = true
	}
	if warning != "" {
		response["warning"] = warning
	}
	apiOK(w, response)
}

// syncOpenWrtGatewayConf mirrors one or more shared LAN CIDRs into the
// OpenWrt installer config and invokes the UCI/nft sync helper when present.
// It never leaves core settings and firewall/UCI configuration silently out of
// sync: callers receive a warning if the helper is missing or fails.
func syncOpenWrtGatewayConf(sharedLANs []string) (bool, string) {
	data, err := os.ReadFile(openWrtGatewayConfPath)
	if err != nil {
		if os.IsNotExist(err) {
			return false, ""
		}
		return false, "无法读取 " + openWrtGatewayConfPath + "，未同步 OpenWrt 网关配置"
	}
	value := strings.Join(sharedLANs, " ")
	first := ""
	if len(sharedLANs) > 0 {
		first = strings.TrimSpace(sharedLANs[0])
	}
	next := string(data)
	if gatewayConfLanCidrsPattern.MatchString(next) {
		next = gatewayConfLanCidrsPattern.ReplaceAllString(next, "LAN_CIDRS='"+shellSingleQuote(value)+"'")
	} else {
		if !strings.HasSuffix(next, "\n") {
			next += "\n"
		}
		next += "LAN_CIDRS='" + shellSingleQuote(value) + "'\n"
	}
	if gatewayConfLanCidrPattern.MatchString(next) {
		next = gatewayConfLanCidrPattern.ReplaceAllString(next, "LAN_CIDR='"+shellSingleQuote(first)+"'")
	} else {
		if !strings.HasSuffix(next, "\n") {
			next += "\n"
		}
		next += "LAN_CIDR='" + shellSingleQuote(first) + "'\n"
	}
	info, statErr := os.Stat(openWrtGatewayConfPath)
	mode := os.FileMode(0644)
	if statErr == nil {
		mode = info.Mode().Perm()
	}
	if err := os.WriteFile(openWrtGatewayConfPath, []byte(next), mode); err != nil {
		return false, "更新 OpenWrt gateway.conf 失败（需 root 权限）；请在安装脚本中更新防火墙网段"
	}
	if _, statErr := os.Stat(openWrtGatewaySyncPath); statErr != nil {
		return false, "OpenWrt gateway.conf 已更新，但未找到 " + openWrtGatewaySyncPath + "；UCI/nft 防火墙尚未同步，请运行 install.sh 或 gateway-sync --from-conf"
	}
	if err := openWrtGatewaySyncRunner(openWrtGatewaySyncPath); err != nil {
		return false, "OpenWrt gateway.conf 已更新，但网关同步助手执行失败；UCI/nft 防火墙可能尚未生效，请检查 /usr/sbin/gullix-gateway-sync"
	}
	return true, ""
}

func shellSingleQuote(value string) string {
	return strings.ReplaceAll(value, "'", "'\\''")
}
