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

- 启动时优先附加已有核心，不会启动第二个核心。Bootstrap 自动启动遵守核心开机自启开关：存在当前数据目录对应的用户级 `gullix-core.service` 且 `UnitFileState` 为 `disabled` 时，不会通过 `systemctl` 或独立进程启动核心，只允许附加已有核心；`UnitFileState` 为 `enabled` 时，开机由 systemd 启动核心，Web 只等待/附加（unit 为 `activating`/`active` 时等待控制接口），不重复启动。
- 若没有用户级 unit 或用户 systemd 不可用：在未指定 `--no-core-autostart` 时沿用独立核心回退（`gullix-core --data-dir DIR --no-pause`，不使用 `--managed`），并等待控制接口就绪。控制端口被其他进程占用但 gRPC 尚未就绪时返回冲突错误，避免竞态重复启动。
- 页面提供“启动核心 / 停止核心 / 重启核心”。手动点击“启动核心”时，若存在已安装的 unit 仍可执行 `systemctl --user start gullix-core.service`（不会自动 `enable`）。停止核心在 systemd 托管时通过 `systemctl --user stop`，独立核心时通过 `CloseCore` 释放连接、转发与 TUN，Web 管理界面保持运行；关闭浏览器不会停止核心。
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
- **设置**：TUN 开关、同账号自动连接开关（`config/auto-connect-same-account`）、核心开机自启开关与 systemd/linger 状态（详见下一节）、账号服务地址（`config/account-service-url` 并同步 `config/gullix-core.env` 与 CLI/新核心环境变量）、自定义灯塔手动添加/移除（写入核心 `@lighthouse:` 信任并发起连接；**不包含**自动目录发现、延迟探测或托管中继配置）、systemd/自启提示。
- **日志与活动**：核心日志、Web 启动核心日志、Web 管理操作活动记录。
- 账号类操作在进程内串行化，避免并发写 `account.json` 与设备认证状态；失败保留 `account.json` 的语义与 `gullix-init` 一致。
- 所有影响核心/账号的 POST 均要求认证、Origin/Referer 校验、CSRF Token 与输入校验；危险操作在界面二次确认。核心 PassKey、TLS 证书/私钥、`account.json`/token、完整激活 Key、分享码明文等敏感数据不会返回给浏览器；公开接口只返回安全子集。

### 构建

`deploy/node/build-release.ps1` 的 Linux 目标会自动在节点包中构建并打包 `gullix-web`（与 `gullix-core`、`gullix-init`、`gullix-tui` 一起交付），`install.sh`、`install-v3s.sh`、`package.py`、`package-v3s.py` 已包含 `gullix-web`。Windows 目标不变。


## 核心开机自启（systemd 用户服务）

Linux 节点采用**单一明确的用户级 systemd 方案**：每个 Gullix 用户对应 `~/.config/systemd/user/gullix-core.service` 与 `gullix-web.service`。本项目的安装脚本不管理系统级（`/etc/systemd/system`）单元；如需 root/系统级安装，请按本方案自行放在 `/etc/systemd/system` 并设置对应 `User=`（此时 Web 的“核心开机自启”开关仅识别用户级 `gullix-core.service`，不会伪装成系统级控制）。

### 安装脚本与单元

- `sh install.sh --service [--name NODE] [--prefix DIR] [--data-dir DIR] [--web-listen ADDR]` 默认会：
  - 安装 `gullix-core`、`gullix-init`、`gullix-tui`、`gullix-web`；
  - 创建并启用用户级 `gullix-core.service` 与 `gullix-web.service`，并立即启动/重启它们；`gullix-web.service` 不声明 `Wants=`/`Requires=` 拉核心，Web 启动只等待/附加核心；
  - 使用安装时的**实际绝对路径**生成两个单元文件（路径通过 systemd 转义与双引号处理空格、`%`、`$` 等字符，`--data-dir` 实际值也可含空格/特殊字符）；
  - `gullix-core.service` 通过 `EnvironmentFile=-<数据目录>/config/gullix-core.env` 读取 Web 写入的账号服务地址环境（文件不存在时忽略）；
  - 生成 600 权限的随机管理员口令文件（若不存在），只提示路径不打印口令；
  - 若当前用户尚未启用 linger，打印明确提示：`loginctl enable-linger <user>`（不宣称未登录开机自启已生效）。
- `--web-listen ADDR` 默认为 `127.0.0.1:8787`，只用于生成 `gullix-web.service` 的 `--listen` 参数，便于隔离测试指定非默认端口。
- 不带 `--service` 时仅安装二进制与符号链接，不创建/启用 systemd 单元（保持旧参数兼容）。
- 包内另附 `gullix-core.service` 与 `gullix-web.service` 示例（`%h` 默认用户目录路径，按实际安装前缀/数据目录调整）。

### linger 与真实开机自启条件

用户级服务要在**未登录、系统启动阶段**拉起，必须启用 systemd linger：

```sh
loginctl enable-linger "$USER"          # 需要管理员/策略允许；启用后开机即启动用户级单元
loginctl show-user "$USER" -p Linger    # 期望 Linger=yes
ls -l "/var/lib/systemd/linger/$USER"   # 或检查 linger 标记文件
```

- 核心开机自启开启（`gullix-core.service` 为 enabled）且 linger 已启用：开机/系统启动时由 systemd 启动核心，无需登录；用户登录时同样按单元启动。`gullix-web.service` 不使用 `Wants=`/`Requires=` 拉核心，Web 启动时只等待/附加 systemd 启动的核心，不重复启动。
- 核心开机自启开启但 linger 未启用：开机不会自动启动核心；Web 设置页与 API 会显示 `lingerEnabled:false` 以及明确警告和 `loginctl enable-linger <user>` 命令，不把“已 enable”误报为“未登录也生效”。
- 核心开机自启关闭（disabled）：`gullix-core.service` 不会被 systemd 在开机时自动启动，**Web 服务开机启动时也不会拉起核心**（既不会 `systemctl --user start`，也不会派生独立核心进程），只允许附加已经在运行的核心。需要使用时在 Web 概览页手动点击“启动核心”，该操作会执行 `systemctl --user start gullix-core.service`，但不会重新 `enable` 开机自启。
  - `install.sh --service` 默认同时启用 `gullix-core.service` 与 `gullix-web.service`；之后若通过 Web 设置页或 `systemctl --user disable gullix-core.service` 关闭核心开机自启，即使 `gullix-web.service` 随 linger 开机启动，也不会自动拉起核心。`--no-core-autostart` 仍是禁止 Web 主动启动核心的硬开关（仅附加已有核心），不需要用它来让“关闭核心自启”生效。
- 检查命令：`systemctl --user is-enabled gullix-core.service`、`systemctl --user is-active gullix-core.service`、`systemctl --user status gullix-core.service gullix-web.service`。

### Web 设置页 / API：核心开机自启

- Web 设置页有“核心开机自启（systemd 用户服务）”面板，显示：unit 是否存在/已安装、是否 enabled、当前 active/activating/inactive/failed 状态、是否由 systemd 托管（`systemdManaged`）、当前核心是否被 Web 附加、linger 状态（已知/启用/用户）以及警告/提示命令。
- 按钮行为：
  - **开启核心开机自启**：执行 `systemctl --user enable gullix-core.service`，随后 `systemctl --user start gullix-core.service`；返回最新状态与 linger 警告。
  - **关闭核心开机自启**：执行 `systemctl --user disable gullix-core.service`，**仅取消开机自启，不停止当前运行中的核心**（界面明确说明；停止当前核心请使用概览页“停止核心”按钮）。
- 登录后的 API（需会话 Cookie、Origin/Referer 与 CSRF）：
  - `GET /api/settings/core-autostart` → `{ok:true, coreAutostart:{...}}`
  - `POST /api/settings/core-autostart` body `{"enabled":true|false}` → 最新 `coreAutostart`、`message`、`warning`
  - `GET /api/settings` 同样包含 `coreAutostart` 对象。
  - 状态字段：`supported`、`unitName`、`unitExists`、`enabled`、`active`、`activeState`、`subState`、`systemdManaged`、`mainPid`、`coreReachable`、`managedByWeb`、`lingerEnabled`、`lingerKnown`、`lingerUser`、`lingerWarning`、`warning`、`error`。
- 错误处理：非 Linux 返回 `核心开机自启仅支持 Linux`（POST 400；GET 状态 `supported:false`）；未安装 `gullix-core.service` 返回 409 并提示运行 `install.sh --service`；用户 systemd/DBus/XDG_RUNTIME_DIR 不可用返回 503 与可读提示；权限不足返回 403；systemd 其他失败返回可读 `systemctl` 提示，不把内部敏感输出返回页面。
- 若用户级 `gullix-core.service` 的 `ExecStart --data-dir` 与当前 Web 数据目录不一致，状态会显示警告；Web 不会启动/停止该不相关单元。手动启停/重启回退为当前数据目录的独立核心；Bootstrap 仍遵守其 `enabled`/`disabled` 开关且不操作该不相关单元，避免连错核心。

### Web 生命周期与 systemd 协调（避免双核心）

- **优先附加**：Web 启动时先探测核心控制 gRPC；已运行则直接附加，不启动任何进程/单元。
- **Bootstrap 自动启动尊重核心自启开关**（存在用户级 `gullix-core.service` 时）：
  - `UnitFileState` 为 `disabled`：Bootstrap **不调用 `systemctl --user start`，也不派生独立核心**，只在已有核心运行时附加。手动页面按钮或 `POST /api/core/start` 仍会启动一次 `systemctl --user start gullix-core.service`（不自动 `enable`）。
  - `UnitFileState` 为 `enabled`：由 systemd 负责开机启动，Bootstrap 不调用 `start`/`restart`、不派生独立核心；unit 为 `active`/`activating` 时只等待控制接口并附加。
  - 无用户级 unit 或用户 systemd 不可用：保留上述独立核心回退；`--no-core-autostart` 仍禁止 Web 启动核心。
- **unit 存在且属于当前数据目录、用户级 systemd 可用（手动启停/重启）**：
  - `Start`：若核心已运行→附加；若 unit 处于 `activating`/active→等待控制接口就绪并附加，**不调用启动、不派生第二个核心**；若 unit inactive→先检查控制端口未被占用，再 `systemctl --user start gullix-core.service`，等待核心控制接口就绪（不自动 `enable`）。
  - `Stop`：unit 运行/启动中→`systemctl --user stop gullix-core.service`，等待 unit 停止且控制接口不可达；Web 保持运行；不再用 `CloseCore` 抢进程。
  - `Restart`：unit 运行/启动中→`systemctl --user restart gullix-core.service` 并等待就绪；若 unit inactive 但存在独立核心→先通过 `CloseCore` 停止独立核心，待端口释放后通过 `systemctl --user start` 启动 unit，确保同一时刻只有一个核心。
  - 上述通过 systemd 启动的核心不使用 `--managed`；关闭浏览器或停止 Web 服务不会停止核心。
- **unit 不存在 / 用户级 systemd 不可用**：沿用原有独立核心逻辑（`gullix-core --data-dir DIR --no-pause`，不允许重复进程，控制端口占用检测），停止/重启通过 `CloseCore`；不受影响。
- `--no-core-autostart` 仍然禁止 Web 主动启动核心（自动启动与手动启动均仅附加已有核心）。
- Web 写入账号服务地址时同时更新 `config/account-service-url` 与 `config/gullix-core.env`；生成的核心 unit 通过 `EnvironmentFile` 加载后者；`gullix-init` 子进程继续通过 `GULLIX_PORTAL_URL` 注入立即生效，已运行核心需重启后生效。

### 隔离测试与生产部署

**生产部署（推荐）**：

```sh
sh install.sh --service --name MyNode
loginctl enable-linger "$USER"
systemctl --user status gullix-core.service gullix-web.service
systemctl --user is-enabled gullix-core.service   # enabled
loginctl show-user "$USER" -p Linger              # Linger=yes 后未登录开机自启才生效
# 本机浏览器访问 http://127.0.0.1:8787/，口令见输出中的 config/web-admin-password 路径
```

**BHF-b 隔离验证/测试环境建议**（不要触碰生产 `gullix-activation`、Nginx、8788/9000/5502/5504 端口与生产 state）：

1. 创建独立测试用户（如 `gullixtest`），必要时 `loginctl enable-linger gullixtest` 以获得可用的 `systemctl --user` 会话；在 `/tmp` 或独立目录解包 Linux 节点包。
2. 为测试用户创建独立数据目录（可用含空格的路径验证转义），用 `gullix-init --dir <data> --name TestNode` 创建临时身份，并把 `config/core.ini` 的 `CommonConfig.CoreGRPCAddr` 改为如 `127.0.0.1:19090`、`listenPort` 改为如 `15502`（避开生产端口）。
3. 以测试用户运行 `sh install.sh --service --prefix <test-prefix> --data-dir <data> --web-listen 127.0.0.1:18787`；使用 `runuser -u <user> -- env HOME=... XDG_RUNTIME_DIR=/run/user/$(id -u <user>) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u <user>)/bus ...` 方式执行 `systemctl --user` 管理测试单元。
4. 通过临时 Web 端口（如 18787）登录测试并验证：核心已由 systemd 启动、Web 附加且仅一个核心进程、停止/重启 Web 服务核心仍在；开启核心自启后关闭（unit 变 `disabled` 且核心保持运行）；停止核心和 Web（保持 linger）后只启动 `gullix-web.service` 模拟开机，确认 `gullix-core.service` 未启动、无核心进程、Web 页面显示核心未运行；通过 Web 手动启动核心成功且 unit 仍为 `disabled`；开启自启后模拟 systemd 先启动核心、Web 后启动只附加不重复；检查 `loginctl show-user <user> -p Linger` 与 `/var/lib/systemd/linger/<user>`。
5. 测试结束清理：`systemctl --user disable --now gullix-core.service gullix-web.service`、删除测试用户单元与数据目录、`loginctl disable-linger <user>`、`userdel -r <user>`，并确认生产 `gullix-activation` 仍 active、生产端口/state 未改变。不要通过重启 BHF-b 主机来验证开机自启。

## 界面语言 / Interface language

在 Windows 或 Linux 中按 `7` 打开设置，选中 **界面语言** 后按 Enter，选择 **简体中文** 或 **English**。切换即时生效，并保存在当前数据目录的 `config/tui.json` 中。也可以直接运行 `:language zh-CN` 或 `:language en`。

On Windows or Linux, press 7 to open **Settings**. Select **Interface language**, press Enter, then choose **简体中文** or **English**. Your choice takes effect immediately and is saved in the current data directory.

## 本机公钥 / Local public key

按 `7` 打开设置，选中 **本机公钥**，按 Enter 查看当前数据目录中的完整公钥。核心离线时也可以查看。

Press `7` to open **Settings**, select **Local public key**, and press Enter to view the full key for the current data directory. The key is available while the core is offline.

## 检查更新 / Check for updates

TUI 启动时不会自动检查更新或弹出更新提示。需要检查时按 `7` 打开设置，选中 **检查更新 / Check for updates** 后按 Enter，或运行 `:check-update`；有新版本时才显示版本、下载地址和更新内容。终端从官网的 `SHA256SUMS` 选择与当前系统和 CPU 架构匹配的 TUI 包。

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
