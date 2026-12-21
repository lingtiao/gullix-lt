package tui

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"net/http"
	"regexp"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"

	"core/account"
)

const (
	checkUpdateCommand = "check-update"
	maxChecksumList    = 256 * 1024
)

var releaseVersionPattern = regexp.MustCompile(`^[0-9]{1,6}\.[0-9]{1,6}(\.[0-9]{1,6})?$`)

type updateCheckDone struct {
	result tuiRelease
	err    error
}

func (m *terminal) checkUpdate(manual bool) {
	if manual {
		m.updateCheckManual = true
		m.pendingUpdate = nil
		m.notice = tr("正在检查更新…", "Checking for updates…")
	}
	if m.jobs[checkUpdateCommand] {
		return
	}
	m.jobs[checkUpdateCommand] = true
	portal, version := account.PortalURL, m.version
	m.workers.Go(func() {
		result, err := checkTUIRelease(m.ctx, portal, version, runtime.GOOS, runtime.GOARCH, fetchReleaseNotes)
		post(m.ctx, m.updates, nil, updateCheckDone{result, err})
	})
}

func (m *terminal) receiveUpdate(done updateCheckDone) {
	delete(m.jobs, checkUpdateCommand)
	manual := m.updateCheckManual
	m.updateCheckManual = false
	if done.err != nil {
		if manual {
			m.inform("ERROR", rpcMessage(done.err))
		}
		return
	}
	if manual {
		m.inform("OK", done.result.message)
	}
	if manual || done.result.newer {
		m.pendingUpdate = &done.result
		m.showPendingUpdate()
	}
}

func (m *terminal) showPendingUpdate() {
	if m.overlay != nil || m.pendingUpdate == nil {
		return
	}
	result := m.pendingUpdate
	m.pendingUpdate = nil
	m.showText(result.message.render(m.prefs.Language), renderLines(result.detail, m.prefs.Language))
}

type tuiRelease struct {
	message message
	detail  []message
	newer   bool
}

func checkTUIRelease(ctx context.Context, portal, installed, goos, goarch string, loadNotes func(context.Context, string, string) string) (tuiRelease, error) {
	result := tuiRelease{detail: []message{tr("当前版本  %s", "Installed version  %s", installed)}}
	prefix, suffix := tuiPackagePattern(goos, goarch)
	if prefix == "" {
		result.message = tr("当前平台暂无发布包", "No package is published for this platform")
		result.detail = append(result.detail, result.message)
		return result, nil
	}
	localVersion, ok := versionParts(installed)
	if !ok {
		return result, tr("无法识别当前 TUI 版本号", "Could not recognize the installed TUI version")
	}

	checkCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	downloads := strings.TrimRight(portal, "/") + "/downloads/"
	client := &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error {
		return http.ErrUseLastResponse
	}}
	req, err := http.NewRequestWithContext(checkCtx, http.MethodGet, downloads+"SHA256SUMS", nil)
	if err != nil {
		return result, tr("官网下载地址无效", "Invalid official downloads address")
	}
	req.Header.Set("Cache-Control", "no-cache")
	resp, err := client.Do(req)
	if err != nil {
		return result, tr("无法读取官网校验清单，请检查网络", "Could not reach the official checksum list. Check your connection")
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return result, tr("官网校验清单暂不可用（HTTP %d）", "The official checksum list is unavailable (HTTP %d)", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, maxChecksumList+1))
	if err != nil || len(body) > maxChecksumList {
		return result, tr("无法读取官网校验清单", "Could not read the official checksum list")
	}
	latest, err := latestTUIPackage(string(body), prefix, suffix)
	if err != nil {
		return result, err
	}
	if latest.filename == "" {
		result.message = tr("官网暂无当前平台的 TUI 安装包", "No TUI package is published for this platform")
		result.detail = append(result.detail, result.message)
		return result, nil
	}

	download := downloads + latest.filename
	probe, err := http.NewRequestWithContext(checkCtx, http.MethodHead, download, nil)
	if err != nil {
		return result, tr("TUI 安装包地址无效", "Invalid TUI package address")
	}
	probe.Header.Set("Cache-Control", "no-cache")
	asset, err := client.Do(probe)
	if err != nil {
		return result, tr("无法确认官网 TUI 安装包是否可下载", "Could not reach the published TUI package")
	}
	defer asset.Body.Close()
	if asset.StatusCode != http.StatusOK || strings.HasPrefix(asset.Header.Get("Content-Type"), "text/html") {
		return result, tr("清单中的 TUI 安装包暂不可下载", "The listed TUI package is unavailable for download")
	}

	result.detail = append(result.detail, tr("官网版本  %s", "Published version  %s", latest.version))
	switch slices.Compare(latest.parts[:], localVersion[:]) {
	case 1:
		result.newer = true
		result.message = tr("发现新版本 %s", "Update available · %s", latest.version)
		result.detail = append(result.detail, literal(download), tr("请前往官网下载并更新。", "Please download and update from the official website."), literal(""), tr("更新内容", "Release notes"))
		notes := loadNotes(ctx, portal, latest.version)
		if notes == "" {
			result.detail = append(result.detail, tr("暂无发布说明。", "Release notes are unavailable."))
		} else {
			for line := range strings.SplitSeq(notes, "\n") {
				result.detail = append(result.detail, literal(line))
			}
		}
	case 0:
		result.message = tr("已是最新版本", "You have the latest release")
		result.detail = append(result.detail, result.message)
	case -1:
		result.message = tr("当前版本高于官网发布版本", "Installed version is newer than the published release")
		result.detail = append(result.detail, result.message)
	}
	return result, nil
}

const githubReleaseAPI = "https://api.github.com/repos/Gullix-Development-Team/Gullix/releases/tags/"

func fetchReleaseNotes(ctx context.Context, portal, version string) string {
	return readReleaseNotes(ctx, portal, githubReleaseAPI, version)
}

func readReleaseNotes(ctx context.Context, portal, githubAPI, version string) string {
	var manifest struct {
		Version string `json:"version"`
		Notes   string `json:"notes"`
	}
	if releaseJSON(ctx, strings.TrimRight(portal, "/")+"/downloads/release.json", &manifest) && manifest.Version == version {
		if notes := cleanReleaseNotes(manifest.Notes); notes != "" {
			return notes
		}
	}
	var github struct {
		Tag        string `json:"tag_name"`
		Body       string `json:"body"`
		Draft      bool   `json:"draft"`
		Prerelease bool   `json:"prerelease"`
	}
	tag := "v" + version
	if releaseJSON(ctx, githubAPI+tag, &github) && github.Tag == tag && !github.Draft && !github.Prerelease {
		return cleanReleaseNotes(github.Body)
	}
	return ""
}

func releaseJSON(ctx context.Context, address string, out any) bool {
	ctx, cancel := context.WithTimeout(ctx, 4*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, address, nil)
	if err != nil {
		return false
	}
	response, err := http.DefaultClient.Do(req)
	if err != nil {
		return false
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return false
	}
	body, err := io.ReadAll(io.LimitReader(response.Body, maxReleaseDocument+1))
	return err == nil && len(body) <= maxReleaseDocument && json.Unmarshal(body, out) == nil
}

const maxReleaseDocument = 256 * 1024

func cleanReleaseNotes(text string) string {
	return strings.TrimSpace(strings.Map(func(r rune) rune {
		switch r {
		case '\n':
			return r
		case '\t':
			return ' '
		}
		if unicode.IsControl(r) {
			return -1
		}
		return r
	}, text))
}

func tuiPackagePattern(goos, goarch string) (prefix, suffix string) {
	if goarch == "386" {
		goarch = "x86"
	}
	switch goos {
	case "windows":
		if goarch == "amd64" || goarch == "arm64" || goarch == "x86" {
			return "Gullix-TUI-", "-windows-" + goarch + "-Setup.exe"
		}
	case "linux":
		switch goarch {
		case "arm":
			return "Gullix-node-", "-linux-armv7.tar.gz"
		case "amd64", "arm64", "x86":
			return "Gullix-node-", "-linux-" + goarch + ".tar.gz"
		}
	}
	return "", ""
}

func versionParts(version string) (parts [3]int, ok bool) {
	if !releaseVersionPattern.MatchString(version) {
		return parts, false
	}
	for i, part := range strings.Split(version, ".") {
		parts[i], _ = strconv.Atoi(part)
	}
	return parts, true
}

type tuiPackage struct {
	filename, version string
	parts             [3]int
}

func latestTUIPackage(body, prefix, suffix string) (tuiPackage, error) {
	var latest tuiPackage
	validList := false
	for line := range strings.SplitSeq(body, "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 || len(fields[0]) != 2*sha256.Size {
			continue
		}
		if _, err := hex.DecodeString(fields[0]); err != nil {
			continue
		}
		validList = true
		if len(fields) != 2 {
			continue
		}
		filename := strings.TrimPrefix(fields[1], "*")
		version, found := strings.CutPrefix(filename, prefix)
		if !found {
			continue
		}
		version, found = strings.CutSuffix(version, suffix)
		if !found {
			continue
		}
		parts, ok := versionParts(version)
		if ok && (latest.filename == "" || slices.Compare(parts[:], latest.parts[:]) > 0) {
			latest = tuiPackage{filename, version, parts}
		}
	}
	if !validList {
		return tuiPackage{}, tr("官网校验清单格式无效", "Invalid official checksum list")
	}
	return latest, nil
}
