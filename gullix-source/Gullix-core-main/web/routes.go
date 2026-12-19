package web

import (
	"net/http"
	"os"
	"regexp"
	"strings"
)

var openWrtGatewayConfPath = "/etc/gullix/gateway.conf"
var gatewayConfLanCidrPattern = regexp.MustCompile("(?m)^LAN_CIDR='[^']*'")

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

// syncOpenWrtGatewayConf best-effort mirrors a single shared LAN CIDR into the
// OpenWrt installer config. It never edits nftables; firewall rules are still
// applied/reloaded by deploy/openwrt/install.sh --gateway --lan-cidr ...
func syncOpenWrtGatewayConf(sharedLANs []string) (bool, string) {
	data, err := os.ReadFile(openWrtGatewayConfPath)
	if err != nil {
		if os.IsNotExist(err) {
			return false, ""
		}
		return false, "无法读取 " + openWrtGatewayConfPath + "，未同步 OpenWrt 网关配置"
	}
	if len(sharedLANs) > 1 {
		return false, "OpenWrt gateway.conf/防火墙仅支持单个 LAN_CIDR，未自动同步；请使用 install.sh --gateway --lan-cidr 更新防火墙网段"
	}
	value := ""
	if len(sharedLANs) == 1 {
		value = strings.TrimSpace(sharedLANs[0])
	}
	if !gatewayConfLanCidrPattern.Match(data) {
		return false, "OpenWrt gateway.conf 未包含 LAN_CIDR，未同步"
	}
	next := gatewayConfLanCidrPattern.ReplaceAllString(string(data), "LAN_CIDR='"+value+"'")
	info, statErr := os.Stat(openWrtGatewayConfPath)
	mode := os.FileMode(0644)
	if statErr == nil {
		mode = info.Mode().Perm()
	}
	if err := os.WriteFile(openWrtGatewayConfPath, []byte(next), mode); err != nil {
		return false, "更新 OpenWrt gateway.conf 失败（需 root 权限）；请在安装脚本中更新防火墙网段"
	}
	return true, ""
}
