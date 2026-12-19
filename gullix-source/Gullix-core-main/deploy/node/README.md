# Gullix TUI 26.1

Gullix TUI 与配套核心可在 Linux amd64、arm64、armv7 和 Windows 10/11 x64、ARM64 运行。安装包包含核心与身份初始化器。每个包有独立 SHA-256 校验文件。

## Windows 安装

双击匹配架构的 `Gullix-TUI-26.1-windows-*-Setup.exe`，然后从开始菜单打开 **Gullix TUI**。默认按当前用户安装。安装向导可选简体中文或 English。向导的选择会作为 TUI 的初始语言，TUI 内已保存的语言优先。无人值守安装可传入 `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`，并用 `/LANG=zh_CN` 或 `/LANG=en` 指定安装语言。

默认身份目录是 `%LOCALAPPDATA%\Gullix\Terminal`。首次进入按 `a` 创建身份，再按 `a` 启动核心。已有 Windows 图形版或其他 Gullix 身份时，可从终端使用 `gullix-tui.exe --data-dir "C:\path\to\Gullix"`。选择正确架构的安装包可获得相应的 Wintun DLL。启用 TUN 时以管理员身份运行核心，并让双方互信、都开启 TUN。

## Linux 一键部署

解压与机器架构匹配的 `Gullix-node-26.1-linux-*.tar.gz`，进入解压目录，执行以下命令。

```sh
sh install.sh --name MyNode
"$HOME/.local/bin/gullix-tui"
```

使用 systemd 的常驻节点可在登录用户会话里用同一脚本完成安装、建档和启动服务。

```sh
sh install.sh --service --name MyNode
systemctl --user status gullix-core.service
"$HOME/.local/bin/gullix-tui"
```

`--prefix DIR` 指定程序目录，`--data-dir DIR` 指定身份目录。默认数据目录是 `$XDG_DATA_HOME/gullix`（设置了绝对路径时）或 `$HOME/.local/share/gullix`。重复运行安装脚本会更新程序并沿用已有身份。需要开机后在登录会话结束时持续运行用户服务的节点，由管理员为对应用户设置 systemd lingering。

便携运行可在解压目录执行 `./gullix-tui`，或保留旧用法，在含 `config/core.ini` 的身份目录里运行。V3s Buildroot 使用 armv7 包附带的 `install-v3s.sh` 或 opkg 包，并以 root 运行 `/usr/local/bin/gullix-tui --data-dir /var/lib/gullix` 附加。现有 V3s 硬件内核需具备 TUN 支持才能启用该功能。

V3s 开机服务在后台等待 UTC 系统时间达到 2026 年 1 月 1 日，再生成本地控制证书并开始监听。有效的 RTC 时间可用于离线启动。如果 RTC 从 1970 年开始，服务会留在等待状态，直到系统校时或收到停止信号。

## Web 管理界面（Linux 节点）

Linux 节点包同时包含 `gullix-web`，无 GUI 环境可直接用浏览器管理节点。默认只监听本机回环地址 `127.0.0.1:8787`，通过核心现有的本地 TLS gRPC 控制接口操作核心，并通过 `gullix-init` 的 arguments 数组（非 shell）执行账号、好友、分享码、信任与解绑操作；所有前端 HTML/CSS/JS 均内嵌在二进制中，不依赖 Node/npm/CDN。

### 启动与管理员口令

```sh
# 直接运行（默认数据目录 ~/.local/share/gullix 或当前身份目录）
gullix-web --data-dir "$HOME/.local/share/gullix"

# 指定监听地址
gullix-web --data-dir "$HOME/.local/share/gullix" --listen 127.0.0.1:8787
```

- 管理口令优先读取环境变量 `GULLIX_WEB_PASSWORD`；未设置时读取 `<数据目录>/config/web-admin-password`（可用 `--password-file` 或 `GULLIX_WEB_PASSWORD_FILE` 覆盖）。
- 使用安装脚本 `install.sh --service` 时会自动生成 32 字节随机口令文件（权限 600，若已存在不覆盖），脚本和日志只显示文件路径、不显示口令值。手工部署可执行：
  ```sh
  umask 077
  openssl rand -hex 32 > "$HOME/.local/share/gullix/config/web-admin-password"
  chmod 600 "$HOME/.local/share/gullix/config/web-admin-password"
  cat "$HOME/.local/share/gullix/config/web-admin-password"   # 仅在本机读取，用于登录
  ```
- 口令文件不存在或为空、且未设置环境变量时，`gullix-web` 会拒绝启动并提示创建口令文件。口令不会写入仓库、日志、HTML、响应或 URL；登录后使用 HttpOnly + SameSite=Strict 会话 Cookie，POST 请求校验 Origin/Referer 与 CSRF Token，登录失败按来源 IP 限速。
- 可选配置文件：`<数据目录>/config/gullix-web.json`，支持 `listen`、`allow_remote`、`password_file`、`core_bin`、`init_bin`、`core_addr`、`no_core_autostart`。优先级：命令行参数 > 环境变量（`GULLIX_WEB_LISTEN`、`GULLIX_WEB_ALLOW_REMOTE`、`GULLIX_WEB_PASSWORD_FILE`、`GULLIX_CORE_BIN`、`GULLIX_INIT_BIN`、`GULLIX_CORE_ADDR`、`GULLIX_WEB_NO_CORE_AUTOSTART`）> 配置文件 > 默认值。
- 常用参数：`--data-dir`、`--listen`、`--allow-remote`、`--password-file`、`--core-bin`、`--init-bin`、`--core-addr`、`--no-core-autostart`、`--config`、`--version`。

### 核心生命周期

- 启动时优先附加已有核心；若核心未运行且未指定 `--no-core-autostart`，`gullix-web` 会在确认控制端口未被占用后启动独立核心进程（`gullix-core --data-dir DIR --no-pause`，不使用 `--managed`），并等待控制接口就绪。
- 已在运行的核心直接附加，不会启动第二个核心；控制端口被其他进程占用但 gRPC 尚未就绪时返回冲突错误，避免竞态重复启动。
- 页面提供“启动核心 / 停止核心 / 重启核心”。停止核心通过核心 `CloseCore` 释放现有连接、转发与 TUN，Web 管理界面保持运行；关闭浏览器不会停止核心。若核心由 systemd 等外部服务管理，停止/重启后的拉起由该服务决定，推荐搭配 `gullix-core.service` 使用。
- 核心日志位于 `<数据目录>/logs/core.log`；Web 启动核心的 stdout/stderr 位于 `logs/web-core.log`。页面“日志与活动”可查看脱敏后的核心日志与 Web 管理操作记录（不记录口令、激活 Key、分享码明文、token、PassKey 或 TLS 私钥）。

### systemd 用户服务与日志

`install.sh --service --name NODE` 会生成并启动：

- `gullix-core.service`（核心）
- `gullix-web.service`（Web 管理界面，默认 `--listen 127.0.0.1:8787`）
- `<数据目录>/config/web-admin-password`（权限 600）

```sh
systemctl --user status gullix-core.service gullix-web.service
systemctl --user restart gullix-web.service
journalctl --user -u gullix-web -f
journalctl --user -u gullix-core -f
loginctl enable-linger "$USER"   # 可选：未登录时仍保持用户服务运行
```

包内另附 `gullix-web.service` 单元示例（按实际安装前缀/数据目录调整路径）。修改 `config/gullix-web.json`、`--listen` 或口令来源后需重启 `gullix-web.service`。

### 远程访问（安全步骤）

默认只监听回环地址。远程浏览器推荐以下两种方式之一，不要把管理端口直接明文暴露到公网：

1. **SSH 隧道（最简单、无需改监听）**
   ```sh
   ssh -L 8787:127.0.0.1:8787 user@node.example.com
   # 本地浏览器打开 http://127.0.0.1:8787/
   ```
2. **HTTPS 反向代理 + 保持回环监听**：Nginx 示例：
   ```nginx
   server {
       listen 443 ssl http2;
       server_name gullix.example.com;
       ssl_certificate     /etc/letsencrypt/live/gullix.example.com/fullchain.pem;
       ssl_certificate_key /etc/letsencrypt/live/gullix.example.com/privkey.pem;
       location / {
           proxy_pass http://127.0.0.1:8787;
           proxy_http_version 1.1;
           proxy_set_header Host $host;
           proxy_set_header X-Forwarded-Proto $scheme;
           proxy_set_header X-Real-IP $remote_addr;
           proxy_read_timeout 120s;
       }
   }
   ```
   Caddy 示例：
   ```
   gullix.example.com {
       reverse_proxy 127.0.0.1:8787
   }
   ```
   反向代理必须保留 `Host` 请求头（Origin/Referer 同源校验依赖它）；HTTPS 终止时建议设置 `X-Forwarded-Proto: https`，让会话 Cookie 带 `Secure`。建议在代理层增加访问限制或 VPN/防火墙白名单。
3. **直接监听非回环地址**（不推荐）：必须显式启用：
   ```sh
   gullix-web --data-dir "$HOME/.local/share/gullix" --listen 0.0.0.0:8787 --allow-remote
   ```
   启动日志会打印警告。请自行配置防火墙限制来源，并通过 TLS 反向代理访问；不要在不可信网络上直接使用明文 HTTP 登录。

### 管理功能范围

- **概览**：核心生命周期按钮、连接状态与版本、设备名/公钥、网络诊断、TUN 状态、在线设备数、活跃/已发布转发数、账号服务地址概要。
- **设备**：核心设备列表（在线/离线/同账号/好友/信任/拉黑/灯塔标记）、按公钥或 host:port 连接、断开/重连/移除、信任/移除信任、拉黑/解除拉黑、设备权限（TUN 开关、允许访问全部已发布服务、细规则 Network/Protocol/PortStart/PortEnd 增删；全局转发目标黑名单始终优先）。
- **好友与信任**：账号激活状态（`check`）、激活/重新激活（Key 仅作为 stdin 传给 `gullix-init --account activate`，不作为命令行参数）、解绑当前激活 Key、好友申请列表与同意/拒绝、输入好友激活 Key、解除好友、查看好友设备并发起信任请求、分享码生成（明文仅创建响应返回一次，不落盘/不记日志）、列表/吊销/加入、信任请求待处理（接受并信任/接受一次/拒绝/拉黑）与已发出/取消。
- **服务与转发**：本机发布服务（IP/协议/端口/备注）、删除已发布、活跃转发列表与停止、本机访问映射、转发目标黑名单。
- **设置**：TUN 开关、同账号自动连接开关（`config/auto-connect-same-account`）、账号服务地址（`config/account-service-url` 并注入 CLI/新核心环境变量）、自定义灯塔手动添加/移除（写入核心 `@lighthouse:` 信任并发起连接；**不包含**自动目录发现、延迟探测或托管中继配置）、systemd/自启提示。
- **日志与活动**：核心日志、Web 启动核心日志、Web 管理操作活动记录。
- 账号类操作在进程内串行化，避免并发写 `account.json` 与设备认证状态；失败保留 `account.json` 的语义与 `gullix-init` 一致。
- 所有影响核心/账号的 POST 均要求认证、Origin/Referer 校验、CSRF Token 与输入校验；危险操作在界面二次确认。核心 PassKey、TLS 证书/私钥、`account.json`/token、完整激活 Key、分享码明文等敏感数据不会返回给浏览器；公开接口只返回安全子集。

### 构建

`deploy/node/build-release.ps1` 的 Linux 目标会自动在节点包中构建并打包 `gullix-web`（与 `gullix-core`、`gullix-init`、`gullix-tui` 一起交付），`install.sh`、`install-v3s.sh`、`package.py`、`package-v3s.py` 已包含 `gullix-web`。Windows 目标不变。

## 界面语言 / Interface language

在 Windows 或 Linux 中按 `7` 打开设置，选中 **界面语言** 后按 Enter，选择 **简体中文** 或 **English**。切换即时生效，并保存在当前数据目录的 `config/tui.json` 中。也可以直接运行 `:language zh-CN` 或 `:language en`。

On Windows or Linux, press 7 to open **Settings**. Select **Interface language**, press Enter, then choose **简体中文** or **English**. Your choice takes effect immediately and is saved in the current data directory.

## 本机公钥 / Local public key

按 `7` 打开设置，选中 **本机公钥**，按 Enter 查看当前数据目录中的完整公钥。核心离线时也可以查看。

Press `7` to open **Settings**, select **Local public key**, and press Enter to view the full key for the current data directory. The key is available while the core is offline.

## 检查更新 / Check for updates

TUI 启动时会在后台检查更新。有新版本时，弹窗显示版本、下载地址和更新内容。也可以按 `7` 打开设置，选中 **检查更新 / Check for updates** 后按 Enter，或运行 `:check-update`。终端从官网的 `SHA256SUMS` 选择与当前系统和 CPU 架构匹配的 TUI 包。

发布 TUI 时，在官网下载目录放置安装包及其 `SHA256SUMS` 记录。Windows 使用 `Gullix-TUI-VERSION-windows-ARCH-Setup.exe`，Linux 使用 `Gullix-node-VERSION-linux-ARCH.tar.gz`。图形客户端和 TUI 可从官网 `/downloads/release.json` 读取与 `version` 对应的 `notes` 字符串，也可读取对应 `vVERSION` 标签的 GitHub Release 正文。

## 终端操作

| 按键 | 操作 |
| --- | --- |
| 1–7 | 总览、设备、服务、拓扑、审批、活动、设置 |
| Tab / Shift+Tab | 切换设备或服务子页 |
| 方向键 / PgUp / PgDn | 移动、翻页和滚动 |
| Enter | 打开当前项目的详情或操作 |
| a / f / r | 新建、筛选、刷新 |
| : 或 / | 打开命令面板。支持补全、表单和包含空格的带引号参数 |
| ? / F1 | 快捷键帮助 |
| q / Ctrl+C | 退出 |

`:connect [::1]:5502` 按地址连接，`:connect ADDRESS PUBLIC_KEY` 固定对端身份后尝试地址连接与发现回退。`:pubkey` 与 `:connect` 均可接收设备公钥。服务页可发布 TCP/UDP 服务、浏览对端服务、开启本机回环映射和停止映射。通过设备页管理信任、黑名单、近期开过的连接和收藏。收到接入请求时按 `5`，可接受一次、接受并信任、拒绝、屏蔽五分钟或永久拉黑。

设置页提供设备名、账号、TUN、IPv6 优先、灯塔、终端自动启动核心、明暗配色及总览卡片显示、排序及单卡宽高。官网激活 Key 使用隐藏输入框。已绑定身份在终端启动核心时会先验证账号。独立节点可以在本机运行和配置。已绑定且由 TUI 启动的核心默认探测官网灯塔候选池，其他本机核心可以在设置中显式启用；自定义灯塔使用固定公钥。

TUI 使用此身份目录中的控制证书和本地控制密钥连接回环 gRPC。用 `gullix-tui --data-dir DIR --status` 可检查连接状态并输出 JSON。终端退出时会停止它启动的核心；systemd 或其他程序启动的核心由相应的服务继续管理。升级和迁移需要保存有效数据目录。

## 灯塔部署与集群接入

在自己的 Linux 服务器上部署灯塔，按[自建灯塔部署手册](../lighthouse/README.md)完成安装。具备公网 UDP 地址的实例可申请加入公共目录，联系 **admin@2t2t.top** 完成审核。也可以配置为通过地址和公钥手动使用。

### 管理员签发凭据的受管集群

使用支持目录认证的核心，在独立身份目录初始化灯塔。把该灯塔的 Ed25519 公钥和可入站的公网 UDP 地址交给集群管理员。管理员可在「流量与灯塔」登记成员，并发放单独的成员凭据。把凭据写入该灯塔专用的文件，权限设为仅服务用户可读，然后在同一身份目录的 `config/core.ini` 配置以下选项。

```ini
[LighthouseConfig]
Serve = true
RegistryURL = https://portal.example.com
RegistryTokenFile = /var/lib/gullix-lighthouse/config/registry.token
ManagedRelay = false
```

`RegistryURL` 填管理员提供的 HTTPS 站点根地址。沿用本机的灯塔身份和监听端口，让其他灯塔能到达所登记的 UDP 地址。重启后，目录认证成功会出现在管理页的签入状态。凭据只用于该灯塔，支持吊销和轮换。公网只开放灯塔 UDP 端口，本地管理 gRPC 保持回环监听。

普通成员协助跨站设备发现和打洞。平台中继需要管理员在目录授权，且本机配置启用 `ManagedRelay`。中继转发需要两端在同一座获授权的灯塔建立直接会话，由发起设备的账号承担实际转发流量。账号余额跨灯塔共享，限速在每座灯塔执行。额度分配最多持续 30 秒，撤销或规则变化在下一次分配生效。转发未确认结算时，已分配的额度会暂时保留。

## 从源码打包

在核心目录使用 Go 1.27、Python 3 和 PowerShell。构建 Windows EXE 安装程序还需要 Inno Setup 6，可用 `-InstallerCompiler` 指定可执行路径。打包脚本会校验 Wintun 官方归档，可传入 `-WintunArchive` 指向已下载的归档。

```powershell
.\deploy\node\build-release.ps1 -Targets linux-amd64,linux-arm64,linux-armv7
.\deploy\node\build-release.ps1 -Targets windows-amd64,windows-arm64
```

构建包与校验文件默认输出到 `dist/node`。Windows 安装向导的简体中文文案来自 Inno Setup 的 [ChineseSimplified.isl](https://github.com/jrsoftware/issrc/blob/dfb8c9d5c9926413190ab68923bcd9eecbe448b4/Files/Languages/ChineseSimplified.isl)，其许可随安装程序分发。
