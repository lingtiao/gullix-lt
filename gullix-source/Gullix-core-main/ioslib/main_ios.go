//go:build ios

package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"core/account"
	"core/corelib"
	JettyNat "core/jetty_nat"
	"core/tun"
	"encoding/json"
	"sync"
	"time"
	"unsafe"
)

var (
	libMu         sync.Mutex
	libRuntime    *corelib.Runtime
	libRuntimeDir string
)

func jsonResult(value any) *C.char {
	data, err := json.Marshal(value)
	if err != nil {
		data = []byte(`{"ok":false,"error":"json encode failed"}`)
	}
	return C.CString(string(data))
}

func errorResult(err error, runtime *corelib.Runtime) map[string]any {
	result := map[string]any{"ok": false, "error": err.Error()}
	if runtime != nil {
		result["status"] = runtime.Status()
	}
	return result
}

func stopRuntimeLocked() {
	if libRuntime == nil {
		return
	}
	libRuntime.Stop()
}

//export gullix_core_start
func gullix_core_start(dataDirC *C.char, deviceNameC *C.char) *C.char {
	if dataDirC == nil {
		return jsonResult(map[string]any{"ok": false, "error": "dataDir is null"})
	}
	dataDir := C.GoString(dataDirC)
	deviceName := ""
	if deviceNameC != nil {
		deviceName = C.GoString(deviceNameC)
	}
	if dataDir == "" {
		return jsonResult(map[string]any{"ok": false, "error": "dataDir is empty"})
	}

	libMu.Lock()
	defer libMu.Unlock()
	if libRuntime != nil && libRuntimeDir != dataDir {
		libRuntime.Stop()
		libRuntime = nil
		libRuntimeDir = ""
	}
	if libRuntime == nil {
		libRuntime = corelib.New(corelib.Options{
			DataDir:          dataDir,
			DeviceName:       deviceName,
			InitIfMissing:    true,
			EnableTun:        true,
			DebugLog:         false,
			DiagnosticEvents: false,
		})
		libRuntimeDir = dataDir
	}
	if err := libRuntime.Start(); err != nil {
		return jsonResult(errorResult(err, libRuntime))
	}
	return jsonResult(map[string]any{"ok": true, "status": libRuntime.Status()})
}

//export gullix_core_stop
func gullix_core_stop() *C.char {
	libMu.Lock()
	defer libMu.Unlock()
	if libRuntime == nil {
		return jsonResult(map[string]any{"ok": true, "status": corelib.New(corelib.Options{}).Status()})
	}
	libRuntime.Stop()
	tun.ClearVirtualRoutes()
	return jsonResult(map[string]any{"ok": true, "status": libRuntime.Status()})
}

//export gullix_core_status_json
func gullix_core_status_json() *C.char {
	libMu.Lock()
	defer libMu.Unlock()
	if libRuntime == nil {
		status := corelib.New(corelib.Options{}).Status()
		status.Error = "core not started"
		return jsonResult(map[string]any{"ok": true, "status": status})
	}
	return jsonResult(map[string]any{"ok": true, "status": libRuntime.Status()})
}

//export gullix_core_tun_config_json
func gullix_core_tun_config_json() *C.char {
	autoRoute := true
	if manager := JettyNat.GetManager(); manager != nil {
		autoRoute = manager.GetRouteSettings().AutoRoute
	}
	return jsonResult(map[string]any{
		"localIP":            tun.IOSTunnelLocalIP,
		"baseRoutes":         []string{tun.IOSVirtualRouteBase},
		"includedRoutes":     tun.IncludedRoutes(),
		"managedRoutes":      tun.VirtualManagedRoutes(),
		"autoRoute":          autoRoute,
		"routeBackend":       corelib.RouteBackendIOS,
		"routeConflictScope": corelib.RouteConflictScopeIOS,
		"routeLimitation":    corelib.RouteLimitationIOS,
		"bridgeMagic":        tun.BridgeMagic(),
	})
}

//export gullix_core_attach_tun
func gullix_core_attach_tun(fd C.int) *C.char {
	if err := tun.AttachPacketBridge(int(fd)); err != nil {
		return jsonResult(map[string]any{"ok": false, "error": err.Error(), "bridge": tun.BridgeInfo()})
	}
	return jsonResult(map[string]any{"ok": true, "bridge": tun.BridgeInfo(), "magic": tun.BridgeMagic()})
}

//export gullix_core_detach_tun
func gullix_core_detach_tun() *C.char {
	if err := tun.DetachPacketBridge(); err != nil {
		return jsonResult(map[string]any{"ok": false, "error": err.Error(), "bridge": tun.BridgeInfo()})
	}
	return jsonResult(map[string]any{"ok": true, "bridge": tun.BridgeInfo()})
}

//export gullix_core_bridge_magic
func gullix_core_bridge_magic() *C.char {
	return C.CString(tun.BridgeMagic())
}

//export gullix_core_bridge_status_json
func gullix_core_bridge_status_json() *C.char {
	return jsonResult(map[string]any{"ok": true, "bridge": tun.BridgeInfo()})
}

//export gullix_core_bridge_probe
func gullix_core_bridge_probe(timeoutMs C.int) *C.char {
	timeout := time.Duration(timeoutMs) * time.Millisecond
	rtt, err := tun.BridgeProbe(timeout)
	if err != nil {
		return jsonResult(map[string]any{
			"ok":     false,
			"error":  err.Error(),
			"bridge": tun.BridgeInfo(),
		})
	}
	return jsonResult(map[string]any{
		"ok":        true,
		"rttMs":     rtt.Milliseconds(),
		"bridge":    tun.BridgeInfo(),
		"magicSeen": tun.BridgeInfo().ProbeEchoes,
	})
}

//export gullix_control_info_json
func gullix_control_info_json(dataDirC *C.char) *C.char {
	if dataDirC == nil {
		return jsonResult(map[string]any{"ok": false, "error": "dataDir is null"})
	}
	return jsonResult(corelib.ReadControlInfo(C.GoString(dataDirC)))
}

//export gullix_account_action_json
func gullix_account_action_json(dataDirC, actionC, inputC *C.char) *C.char {
	if dataDirC == nil || actionC == nil {
		return jsonResult(map[string]any{"ok": false, "error": "dataDir or action is null"})
	}
	dir := C.GoString(dataDirC)
	action := C.GoString(actionC)
	input := "{}"
	if inputC != nil {
		if value := C.GoString(inputC); value != "" {
			input = value
		}
	}
	timeout := 20 * time.Second
	switch action {
	case "activate":
		timeout = 30 * time.Second
	case "check":
		timeout = 20 * time.Second
	case "peers":
		timeout = 8 * time.Second
	case "unbind":
		timeout = 20 * time.Second
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	result, err := account.RunAction(ctx, dir, action, []byte(input))
	if err != nil {
		code := "error"
		if account.DeviceAuthorizationRejected(err) {
			code = "auth"
		}
		return jsonResult(map[string]any{"ok": false, "error": err.Error(), "code": code})
	}
	return jsonResult(map[string]any{"ok": true, "result": result})
}

//export gullix_core_free
func gullix_core_free(value *C.char) {
	if value != nil {
		C.free(unsafe.Pointer(value))
	}
}

func main() {}
