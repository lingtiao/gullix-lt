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
	"core/corelib"
	"core/load"
	"core/logger"
	"core/version"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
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
	startupCode, err := run(*managed, *clockNotBefore, diagnosticEvents)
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

func run(managed bool, clockNotBefore int64, diagnosticEvents bool) (startupCode string, err error) {
	startupCode = "internal"
	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)
	defer signal.Stop(sigCh)
	if !waitForClock(clockNotBefore, sigCh) {
		return "", nil
	}

	wd, err := os.Getwd()
	if err != nil {
		return startupCode, err
	}
	runtime := corelib.New(corelib.Options{
		DataDir:          wd,
		DebugLog:         !managed && !diagnosticEvents,
		DiagnosticEvents: diagnosticEvents,
	})
	if err := runtime.Start(); err != nil {
		var startupErr *load.StartupError
		if errors.As(err, &startupErr) {
			return string(startupErr.Stage), err
		}
		return startupCode, err
	}
	defer runtime.Stop()

	if managed {
		// The terminal owns the write end of stdin. EOF also covers abrupt parent exit.
		go func() {
			_, _ = io.Copy(io.Discard, os.Stdin)
			runtime.Stop()
		}()
		if _, err := fmt.Fprintln(os.Stdout, "GULLIX_CORE_READY"); err != nil {
			runtime.Stop()
			return startupCode, err
		}
	}
	startupCode = ""
	select {
	case <-sigCh:
	case <-runtime.Done():
	}

	logger.Sugar.Infof("正在关闭...")
	runtime.Stop()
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
