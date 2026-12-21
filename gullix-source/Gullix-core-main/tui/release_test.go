package tui

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"runtime"
	"strings"
	"testing"
	"time"

	"core/account"
	"github.com/gdamore/tcell/v2"
)

func checksumEntry(filename string) string {
	return strings.Repeat("a", 64) + "  " + filename + "\n"
}

func TestCheckTUIRelease(t *testing.T) {
	const (
		linuxARMv7 = "Gullix-node-0.7.4-linux-armv7.tar.gz"
		linuxX86   = "Gullix-node-0.7.5-linux-x86.tar.gz"
		windowsX64 = "Gullix-TUI-0.7.10-windows-amd64-Setup.exe"
		windowsARM = "Gullix-TUI-0.7.11-windows-arm64-Setup.exe"
		windowsX86 = "Gullix-TUI-0.7.12-windows-x86-Setup.exe"
		desktopX64 = "Gullix-9.9.9-Windows-amd64-Setup.exe"
	)
	linuxOnly := checksumEntry(linuxARMv7) + checksumEntry(linuxX86) + checksumEntry("Gullix-node-0.7.12-linux-arm64.tar.gz") + checksumEntry(desktopX64)
	windows := checksumEntry(windowsX64) + checksumEntry("Gullix-TUI-0.7.9-windows-amd64-Setup.exe") + checksumEntry(windowsARM) + checksumEntry(windowsX86) + checksumEntry(desktopX64) +
		strings.Repeat("z", 64) + "  Gullix-TUI-9.0.0-windows-amd64-Setup.exe\n"
	for _, tc := range []struct {
		name, goos, arch, installed string
		catalog, download, want     string
		assetStatus                 int
		wantError                   bool
	}{
		{"Windows x64 uses numeric version order", "windows", "amd64", "0.7.8", windows, windowsX64, "Update available · 0.7.10", http.StatusOK, false},
		{"Windows arm64 finds its own installer", "windows", "arm64", "0.7.9", windows, windowsARM, "Update available · 0.7.11", http.StatusOK, false},
		{"Windows 386 selects the x86 installer", "windows", "386", "0.7.11", windows, windowsX86, "Update available · 0.7.12", http.StatusOK, false},
		{"Linux ARM uses the armv7 node", "linux", "arm", "0.7.3", linuxOnly, linuxARMv7, "Update available · 0.7.4", http.StatusOK, false},
		{"Linux 386 selects the x86 archive", "linux", "386", "0.7.4", linuxOnly, linuxX86, "Update available · 0.7.5", http.StatusOK, false},
		{"installed is current", "linux", "arm", "0.7.4", linuxOnly, linuxARMv7, "You have the latest release", http.StatusOK, false},
		{"installed is ahead", "linux", "arm", "0.7.5", linuxOnly, linuxARMv7, "Installed version is newer than the published release", http.StatusOK, false},
		{"desktop installer is excluded", "windows", "amd64", "0.7.3", linuxOnly, "", "No TUI package is published for this platform", 0, false},
		{"missing installer is reported", "windows", "amd64", "0.7.9", windows, windowsX64, "The listed TUI package is unavailable for download", http.StatusNotFound, true},
		{"annual release recognizes a hotfix", "windows", "amd64", "26.1", checksumEntry("Gullix-TUI-26.1-windows-amd64-Setup.exe") + checksumEntry("Gullix-TUI-26.1.1-windows-amd64-Setup.exe"), "Gullix-TUI-26.1.1-windows-amd64-Setup.exe", "Update available · 26.1.1", http.StatusOK, false},
		{"legacy release recognizes a calendar release", "windows", "amd64", "0.7.5", checksumEntry("Gullix-TUI-26.1-windows-amd64-Setup.exe"), "Gullix-TUI-26.1-windows-amd64-Setup.exe", "Update available · 26.1", http.StatusOK, false},
		{"HTML is not a checksum list", "windows", "amd64", "0.7.3", "<html>Maintenance</html>", "", "Invalid official checksum list", 0, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				switch {
				case r.Method == http.MethodGet && r.URL.Path == "/downloads/SHA256SUMS":
					_, _ = io.WriteString(w, tc.catalog)
				case tc.download != "" && r.Method == http.MethodHead && r.URL.Path == "/downloads/"+tc.download:
					w.WriteHeader(tc.assetStatus)
				default:
					t.Errorf("unexpected request %s %s", r.Method, r.URL)
					w.WriteHeader(http.StatusNotFound)
				}
			}))
			defer server.Close()

			result, err := checkTUIRelease(t.Context(), server.URL, tc.installed, tc.goos, tc.arch, func(_ context.Context, _, _ string) string {
				return "Improved device discovery"
			})
			if tc.wantError {
				if err == nil || rpcMessage(err).render(english) != tc.want {
					t.Fatalf("expected %q, got %v", tc.want, err)
				}
				return
			}
			if err != nil || result.message.render(english) != tc.want {
				t.Fatalf("expected %q, got %q, %v", tc.want, result.message.render(english), err)
			}
			if strings.HasPrefix(tc.want, "Update available") {
				details := strings.Join(renderLines(result.detail, english), "\n")
				if !result.newer || !strings.Contains(details, server.URL+"/downloads/"+tc.download) || !strings.Contains(details, "Improved device discovery") {
					t.Fatalf("result omits the matched TUI download or release notes: %s", details)
				}
			}
		})
	}
}

func TestSettingsDoesNotOfferUpdateCheck(t *testing.T) {
	s, m := simulatedTerminal(t, 116, 26)
	m.prefs.Language = chinese
	press(m, tcell.KeyRune, '7')
	m.draw(s)
	if strings.Contains(screenText(s), "检查更新") {
		t.Fatal("settings still shows an update check action")
	}
	if lookupCommand("check-update") != nil {
		t.Fatal("check-update command is still registered")
	}
}

func TestStartupUpdateWaitsForCurrentDialog(t *testing.T) {
	_, m := simulatedTerminal(t, 80, 26)
	m.prefs.Language = english
	m.showText("Existing dialog", []string{"Device information"})
	m.receive(update{value: updateCheckDone{result: tuiRelease{
		message: tr("发现新版本 26.2", "Update available · 26.2"),
		detail:  []message{literal("Improved device discovery")},
		newer:   true,
	}}})
	if m.overlay.title != "Existing dialog" {
		t.Fatal("startup update replaced the open dialog")
	}
	press(m, tcell.KeyEsc, 0)
	m.showPendingUpdate()
	if m.overlay == nil || m.overlay.title != "Update available · 26.2" || !strings.Contains(strings.Join(m.overlay.lines, "\n"), "Improved device discovery") {
		t.Fatal("startup update did not show the version and notes")
	}
	press(m, tcell.KeyEsc, 0)
	m.receive(update{value: updateCheckDone{result: tuiRelease{message: literal("Current version")}}})
	m.receive(update{value: updateCheckDone{err: literal("Network unavailable")}})
	if m.overlay != nil || m.pendingUpdate != nil || m.notice.render(english) != "" {
		t.Fatal("startup check notified without an update")
	}
}

func TestReleaseNotesMatchThePackageVersion(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/downloads/release.json":
			_, _ = io.WriteString(w, `{"version":"26.2","notes":"Portal notes"}`)
		case "/releases/tags/v26.3", "/releases/tags/v26.4":
			_, _ = io.WriteString(w, `{"tag_name":"v26.3","body":"GitHub notes\r\n- 修复问题\u001b"}`)
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer server.Close()
	check := func(version, want string) {
		t.Helper()
		if notes := readReleaseNotes(t.Context(), server.URL, server.URL+"/releases/tags/", version); notes != want {
			t.Fatalf("release notes = %q, want %q", notes, want)
		}
	}
	check("26.2", "Portal notes")
	check("26.3", "GitHub notes\n- 修复问题")
	check("26.4", "")
}
