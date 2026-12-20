/*
   Copyright (C) 2026  X140J

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU Affero General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU Affero General Public License for more details.

   You should have received a copy of the GNU Affero General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

package main

import (
	"context"
	JettyNat "core/jetty_nat"
	"core/load"
	"core/logger"
	"core/tun"
	"core/version"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"runtime/debug"
	"syscall"
	"time"
)

func main() {
	if version.PrintIfRequested(os.Args[1:]) {
		return
	}
	if handled, err := runPlatformHelper(os.Args[1:]); handled {
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	dataDir := flag.String("data-dir", "", "absolute application data directory")
	noPause := flag.Bool("no-pause", false, "disable interactive failure prompt")
	managed := flag.Bool("managed", false, "signal readiness on stdout and stop when the parent closes stdin")
	clockNotBefore := flag.Int64("clock-not-before", 0, "wait at startup until this Unix time (zero disables waiting)")
	flag.Parse()
	diagnosticEvents := os.Getenv("GULLIX_DIAGNOSTIC_EVENTS") == "1"
	if *dataDir != "" {
		if err := os.Chdir(*dataDir); err != nil {
			if diagnosticEvents {
				fmt.Fprintln(os.Stderr, "GULLIX_START_ERROR data-directory")
			} else {
				fmt.Fprintln(os.Stderr, "cannot open data directory")
			}
			os.Exit(1)
		}
	}
	logger.InitLogger("logs/core.log", !*managed && !diagnosticEvents, diagnosticEvents)
	logger.Sugar.Infof("核心启动: %s", version.Full())
	startupCode, err := run(*managed, *clockNotBefore)
	if err != nil {
		if diagnosticEvents {
			if startupCode != "" {
				// Only the category crosses the process boundary. Full errors stay in core.log.
				_, _ = fmt.Fprintln(os.Stderr, "GULLIX_START_ERROR", startupCode)
			}
		} else {
			_, _ = fmt.Fprintf(os.Stderr, "Gullix 核心启动或运行失败：%v\n", err)
		}
		logger.Sync()
		if !*noPause {
			pauseOnFailure()
		}
		os.Exit(1)
	}
	logger.Sync()
}

func run(managed bool, clockNotBefore int64) (startupCode string, err error) {
	startupCode = "internal"
	defer func() {
		if r := recover(); r != nil {
			err = fmt.Errorf("核心引擎发生致命崩溃 (Panic): %v", r)
			logger.Sugar.Errorw("核心引擎发生致命崩溃", "error", err, "panic_stack", string(debug.Stack()))
		} else if err != nil {
			logger.Sugar.Errorw("核心启动或运行失败", "error", err)
		}
		if m := JettyNat.GetManager(); m != nil {
			m.Cancel()
			m.CloseQUICTransport()
		}
		logger.Sugar.Info("核心引擎已停止")
	}()

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)
	defer signal.Stop(sigCh)
	if !waitForClock(clockNotBefore, sigCh) {
		return "", nil
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	wg, err := load.Load(ctx, cancel)
	if err != nil {
		var startupErr *load.StartupError
		if errors.As(err, &startupErr) {
			return string(startupErr.Stage), err
		}
		return startupCode, err
	}
	if err := tun.StartPlatform(ctx); err != nil {
		cancel()
		wg.Wait()
		return "tun", err
	}

	if managed {
		// The terminal owns the write end of stdin. EOF also covers abrupt parent exit.
		go func() {
			_, _ = io.Copy(io.Discard, os.Stdin)
			cancel()
		}()
		if _, err := fmt.Fprintln(os.Stdout, "GULLIX_CORE_READY"); err != nil {
			cancel()
			wg.Wait()
			return startupCode, err
		}
	}
	startupCode = ""
	select {
	case <-sigCh:
	case <-ctx.Done():
	}

	logger.Sugar.Infof("正在关闭...")
	cancel()
	// 通过 GetManager 读取，避免与启动流程并发读写全局变量
	if m := JettyNat.GetManager(); m != nil {
		m.CloseAllConnection()
		m.Cancel()
	}
	wg.Wait()
	return "", nil
}

func waitForClock(earliest int64, stop <-chan os.Signal) bool {
	if earliest == 0 || time.Now().Unix() >= earliest {
		return true
	}

	logger.Sugar.Infof("Waiting for the system clock to reach %s", time.Unix(earliest, 0).UTC().Format(time.RFC3339))
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-stop:
			return false
		case <-ticker.C:
			if time.Now().Unix() >= earliest {
				return true
			}
		}
	}
}
