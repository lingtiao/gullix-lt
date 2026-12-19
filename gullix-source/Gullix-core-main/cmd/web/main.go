package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"core/web"
)

var version = "dev"

func envBool(name string) (bool, bool) {
	raw, exists := os.LookupEnv(name)
	if !exists {
		return false, false
	}
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "1", "true", "yes", "on":
		return true, true
	case "0", "false", "no", "off":
		return false, true
	default:
		return false, false
	}
}

func pick(flagValue string, visited bool, envName, fileValue, fallback string) string {
	if visited && strings.TrimSpace(flagValue) != "" {
		return strings.TrimSpace(flagValue)
	}
	if envValue := strings.TrimSpace(os.Getenv(envName)); envValue != "" {
		return envValue
	}
	if strings.TrimSpace(fileValue) != "" {
		return strings.TrimSpace(fileValue)
	}
	return fallback
}

func main() {
	dataDirFlag := flag.String("data-dir", "", "Gullix data directory (default GULLIX_DATA_DIR, current identity directory, or ~/.local/share/gullix)")
	listenFlag := flag.String("listen", "", "HTTP listen address (default 127.0.0.1:8787, env GULLIX_WEB_LISTEN)")
	allowRemoteFlag := flag.Bool("allow-remote", false, "explicitly allow binding to a non-loopback address (not recommended without HTTPS reverse proxy)")
	passwordFileFlag := flag.String("password-file", "", "admin password file (default <data-dir>/config/web-admin-password, env GULLIX_WEB_PASSWORD_FILE)")
	coreBinFlag := flag.String("core-bin", "", "path to gullix-core (default sibling binary or PATH)")
	initBinFlag := flag.String("init-bin", "", "path to gullix-init (default sibling binary or PATH)")
	coreAddrFlag := flag.String("core-addr", "", "override core loopback control address (env GULLIX_CORE_ADDR)")
	noAutoFlag := flag.Bool("no-core-autostart", false, "never start gullix-core from the web console; only attach to an existing core")
	configFlag := flag.String("config", "", "optional web JSON config path (default <data-dir>/config/gullix-web.json)")
	showVersion := flag.Bool("version", false, "print gullix-web version and exit")
	flag.Parse()

	if *showVersion {
		fmt.Printf("gullix-web %s\n", version)
		return
	}
	visited := map[string]bool{}
	flag.Visit(func(f *flag.Flag) { visited[f.Name] = true })

	dataDir, err := web.ResolveDataDir(*dataDirFlag)
	if err != nil {
		log.Fatalf("gullix-web: %v", err)
	}
	configPath := strings.TrimSpace(*configFlag)
	if configPath == "" {
		configPath = strings.TrimSpace(os.Getenv("GULLIX_WEB_CONFIG"))
	}
	fileCfg, err := web.LoadFileConfig(dataDir, configPath)
	if err != nil {
		log.Fatalf("gullix-web: %v", err)
	}

	listen := pick(*listenFlag, visited["listen"], "GULLIX_WEB_LISTEN", fileCfg.Listen, "127.0.0.1:8787")
	passwordFile := pick(*passwordFileFlag, visited["password-file"], "GULLIX_WEB_PASSWORD_FILE", fileCfg.PasswordFile, filepath.Join(dataDir, "config", "web-admin-password"))
	coreBinRaw := pick(*coreBinFlag, visited["core-bin"], "GULLIX_CORE_BIN", fileCfg.CoreBin, "")
	initBinRaw := pick(*initBinFlag, visited["init-bin"], "GULLIX_INIT_BIN", fileCfg.InitBin, "")
	coreAddr := pick(*coreAddrFlag, visited["core-addr"], "GULLIX_CORE_ADDR", fileCfg.CoreAddr, "")

	allowRemote := fileCfg.AllowRemote
	if value, ok := envBool("GULLIX_WEB_ALLOW_REMOTE"); ok {
		allowRemote = value
	}
	if visited["allow-remote"] {
		allowRemote = *allowRemoteFlag
	}
	noAutostart := fileCfg.NoCoreAutostart
	if value, ok := envBool("GULLIX_WEB_NO_CORE_AUTOSTART"); ok {
		noAutostart = value
	}
	if visited["no-core-autostart"] {
		noAutostart = *noAutoFlag
	}
	autoStart := !noAutostart

	nonLoopback, err := web.ValidateListenAddress(listen, allowRemote)
	if err != nil {
		log.Fatalf("gullix-web: %v", err)
	}
	if coreAddr != "" {
		if _, err := web.ControlAddress(dataDir, coreAddr); err != nil {
			log.Fatalf("gullix-web: 核心控制地址无效: %v", err)
		}
	}

	password, passwordSource, err := web.LoadAdminPassword(os.Getenv("GULLIX_WEB_PASSWORD"), passwordFile)
	if err != nil {
		log.Fatalf("gullix-web: %v", err)
	}
	if passwordSource == "file" {
		if info, statErr := os.Stat(passwordFile); statErr == nil && info.Mode().Perm()&0o077 != 0 {
			log.Printf("gullix-web: 警告：管理员口令文件 %s 权限过宽，建议 chmod 600", passwordFile)
		}
	}

	coreBinary := web.ResolveExecutable("gullix-core", coreBinRaw)
	initBinary := web.ResolveExecutable("gullix-init", initBinRaw)
	coreClient := web.NewGRPCCore(dataDir, coreAddr)
	bootService := web.NewSystemdManager()
	lifecycle := web.NewCoreManager(dataDir, coreBinary, coreAddr, autoStart, coreClient, bootService)
	accountCLI := web.NewInitCLI(initBinary, dataDir)
	server, err := web.NewServer(web.Config{
		DataDir:       dataDir,
		Listen:        listen,
		AllowRemote:   allowRemote,
		Password:      password,
		PasswordFile:  passwordFile,
		CoreBinary:    coreBinary,
		InitBinary:    initBinary,
		CoreAddr:      coreAddr,
		AutoStartCore: autoStart,
		BootService:   bootService,
	}, coreClient, lifecycle, accountCLI)
	if err != nil {
		log.Fatalf("gullix-web: %v", err)
	}
	password = ""

	listener, err := net.Listen("tcp", listen)
	if err != nil {
		log.Fatalf("gullix-web: 无法监听 %s: %v", listen, err)
	}
	if nonLoopback {
		log.Printf("gullix-web: 警告：正在监听非回环地址 %s；请使用防火墙限制并配置 HTTPS 反向代理，避免明文暴露管理口令", listen)
	}
	httpServer := &http.Server{
		Handler:           server.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
		IdleTimeout:       120 * time.Second,
		MaxHeaderBytes:    1 << 20,
	}

	// Attach to an existing core, or start a standalone core if allowed. This
	// runs in the background so the login page is available immediately.
	go lifecycle.Bootstrap(context.Background())

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	serveErr := make(chan error, 1)
	go func() {
		if err := httpServer.Serve(listener); err != nil && !errors.Is(err, http.ErrServerClosed) {
			serveErr <- err
			return
		}
		serveErr <- nil
	}()
	scope := "仅本机回环"
	if nonLoopback {
		scope = "非回环地址，已显式允许"
	}
	log.Printf("gullix-web %s 已启动: http://%s （%s）", version, listener.Addr().String(), scope)
	log.Printf("数据目录: %s；管理员口令来源: %s", dataDir, map[string]string{"env": "环境变量 GULLIX_WEB_PASSWORD", "file": "口令文件 " + passwordFile}[passwordSource])
	select {
	case <-ctx.Done():
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = httpServer.Shutdown(shutdownCtx)
		log.Printf("gullix-web 已停止；核心进程不会随浏览器或 Web 服务退出而被主动终止")
	case err := <-serveErr:
		if err != nil {
			log.Fatalf("gullix-web: HTTP 服务失败: %v", err)
		}
	}
}
