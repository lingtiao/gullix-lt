# Gullix 端到端真实验证记录（P2）

日期：2026-12-19（CST）  
验证范围：Linux 节点与 Windows 节点的真实核心、真实灯塔、生产激活/好友服务及隔离测试环境。  
说明：以下均为自动/脚本验证记录；独立验收由验收方完成，本文不声明已验收。

## 1. 环境与基线

- 仓库：`D:\project\gullix`，基线提交 `ebbaabd`（Harden Windows installer build and Inno Setup discovery）。
- 本机 Windows：Windows 10.0.19045 amd64；已安装客户端 `C:\Program Files\Gullix` 为最新构建；真实用户数据位于 `%APPDATA%\Gullix\Gullix\Gullix`，本轮测试未使用、未覆盖。
- BHF-b：`root@203.88.112.227`（Ubuntu 22.04，systemd，Go 1.27.0 `/usr/local/go/bin/go`，Node.js 22.22.2）。
- 生产激活服务：`https://active.lt12138.top`（`gullix-activation.service`，本地 127.0.0.1:8788）；生产灯塔：`8.134.201.77:5504`（`BHF 阿里云灯塔`）；Nginx active。
- 本轮未重启、停止、修改生产激活服务、Nginx 或灯塔；未手工编辑 `/opt/gullix-activation/state.json`。临时 Key/设备的创建与吊销全部通过管理 API 完成，管理令牌只在 BHF-b 脚本内部读取，未输出/写入仓库。
- 测试用真实二进制：`/opt/build/out/gullix-core-linux`（含本轮 auto-connect 修复重新构建）、`gullix-web-linux`、`gullix-init-linux`；Windows 侧使用安装目录复制的 `gullix-core.exe`、`gullix-init.exe` 以及由当前源码交叉编译的临时 `gullix-web.exe`。

## 2. 隔离方案

### BHF-b Linux 节点

- 临时运行目录：`/tmp/p2-e2e/run-p2-xxxxxxxx-xxxx/`（权限 700）。
- 6 台临时设备（4 个临时 Key）：
  - A1、A2：同账号 Key A，运行真实核心 + Web 控制端；
  - B1：Key B，运行真实核心 + Web 控制端；
  - C1、C2：Key C，仅运行 Web 控制端（账号操作不需要核心）；
  - D1：Key D，运行真实核心 + Web 控制端。
- 每台设备独立数据目录、独立随机高位 TCP gRPC 端口、Web 端口与 UDP 监听端口；均避开生产 8788/9000/5502/5504 等端口。
- 每台核心独立配置为连接真实线上灯塔 `8.134.201.77:5504`（预先写入临时数据目录的 `config/whitelist` 与 `config/core.ini`），不启用 TUN。
- 所有节点使用生产激活服务进行挑战/激活/好友/分享码/信任/解绑操作；账号令牌保存在各自临时数据目录的 `config/account.json`，不打印。
- 用于调试的本地隔离激活服务实例（`activation-server/server.js`，临时 state 与临时端口 18788）只在生产验证前用于调试修复，验证完成后已停止并删除，不影响生产。

### 本机 Windows 节点

- 临时目录：`%TEMP%\gullix-p2-win-*`，内部 `bin` 与 `data` 独立，端口随机高位（测试使用 51357/51358/50084）。
- 使用安装目录复制出来的 `gullix-core.exe` / `gullix-init.exe`，以及当前源码交叉编译 `gullix-web.exe`（`GOOS=windows GOARCH=amd64 CGO_ENABLED=0`）。
- 通过临时 Key W 在生产激活服务激活，真实灯塔配置同 BHF-b；验证后停止临时核心/Web、删除临时目录，并通过 BHF-b 管理 API 吊销临时 Key。
- 未使用 `%APPDATA%\Gullix`，未修改 `C:\Program Files\Gullix`。

### 临时 Key/设备清理策略

- 管理 API 创建临时 Key（标签带运行 ID）与吊销 Key/分享码；每轮测试的 `finally` 中吊销全部临时 Key 与临时分享码，失败也执行清理。
- 不手工修改 `state.json`；允许保留 revoked 记录与审计记录，汇报中仅列前缀。

## 3. 发现并修复的真实缺陷

**现象**：BHF-b 本地隔离激活服务初次调试时，核心启动后立即拉取同账号 peers 并尝试自动连接，但约 0.5 秒时灯塔握手尚未完成，核心日志记录：

```
同账号设备自动连接 <peer> 失败: 公钥连接与自动中继均失败: 网络连接失败：本机没有可用的灯塔，无法查找目标设备
自动中继：没有同时直连本机和目标的可用中继
```

随后灯塔连接约 1.3 秒后才建立。失败尝试被写入 45 秒 cooldown，且灯塔建立后没有触发重试，导致在 30 秒 peers 刷新窗口内双方无法自动连接。

**根因**：
1. `jetty_nat/account_autoconnect.go` 对所有连接失败统一写入 45 秒 cooldown，未区分“启动阶段尚无可用灯塔”的瞬态条件。
2. `NatInfoManager.register` 建立灯塔连接后没有触发同账号自动连接重试。

**修复**：
- `jetty_nat/connect.go`：新增可识别哨兵 `ErrNoLighthouse`（错误文本保持 `本机没有可用的灯塔` 不变）。
- `jetty_nat/NatInfoManager.go`：无可用灯塔错误同时包装 `ErrPeerNetwork` 与 `ErrNoLighthouse`；新连接建立并验证后，若为发现服务（`@lighthouse:`）则调用重试触发。
- `jetty_nat/account_autoconnect.go`：瞬态 `ErrNoLighthouse` 不写入 45 秒 cooldown；新增 `triggerAccountAutoConnectOnConnect`，仅当新连接为发现服务时触发同账号自动连接重试。
- 新增测试：`TestAccountAutoConnectorRetriesAfterNoLighthouse`、`TestDiscoveryConnectionTriggersAccountAutoConnect`。
- 修复后生产 E2E 场景 1 自动连接耗时 9416 ms（从第二台核心启动到双方 Online，且初始 8 秒内无 Web/GUI 运行）。

## 4. 真实验证用例与结果

主测试脚本运行于 BHF-b，使用生产激活服务与真实灯塔；以下为 14 个通过步骤（PASS）：

| 编号 | 场景 | 结果与证据 |
| --- | --- | --- |
| S1 | 同 Key 无 GUI 自动连接 | PASS。A1/A2 同 Key A，双方核心启动时均无 Web 运行；等待后启动 Web 观察，双方 `/api/devices` 中彼此 `Online`，耗时 9416 ms（≤30s）；每台节点核心进程数均 1。 |
| S1b | Web/GUI 关闭后核心与连接保持 | PASS。停止 A2 Web 后核心 PID 24556 保持存活，A1 仍看到 A2 Online；重启 Web 重新附加后核心 PID 不变、仍单核心。 |
| S2 | 同 Key 服务访问 | PASS。A1 发布 127.0.0.1 TCP echo 服务，A2 通过 `/api/services/open` 创建本机映射（端口 37117），TCP 数据经转发映射往返成功；同 Key 默认 `forward.access` 全量为空条件（允许全部）。 |
| S3a | 跨 Key 好友申请/确认 | PASS。A1 输入 Key B 发起好友申请；B1 接受前 A1 好友列表为空且 B1 设备不显示为好友；B1 在 incoming 中看到申请后接受；双方好友列表与好友设备列表可见（A 账号 A1+A2、B 账号 B1）。 |
| S3b | 跨 Key 在线信任请求 | PASS。A1 先本机 TrustPeer 并提交信任请求；B1 在待处理列表中看到 A1，执行“接受并信任”后返回 `trusted:true`；A1 outgoing 变为 `accepted`，双方白名单均包含对方，连接 Online。 |
| S3c | 重启核心/客户端后信任持久化 | PASS。分别重启 A1、B1 的核心与 Web；好友列表和 `config/whitelist` 信任条目保留；通过手动连接（公钥连接）重新 Online。 |
| S4a | 跨 Key 默认拒绝与细规则授权 | PASS。跨 Key 可信设备默认 grants 为空，A1 打开 B1 发布服务被拒绝（“对端没有访问该转发目标的权限”）；A1 与 B1 分别添加匹配规则 `127.0.0.1 / tcp / 38781-38781` 后权限归一化正确，映射 TCP echo 往返成功。 |
| S4b | 删除规则立即停止并拒绝 | PASS。删除双方规则后 A1 活动转发列表清空，原映射端口连接失败，新 OpenForward 被拒绝。 |
| S4c | 全局转发黑名单优先 | PASS。B1 配置 `forward-blocked-addresses=[127.0.0.1/32]` 后，即使双方存在匹配规则，OpenForward 仍被拒绝（“发布设备禁止访问该转发目标”）；清空后恢复测试环境。 |
| S5a | 离线信任请求 | PASS。停止 B1 核心与 Web 后，A2 发起信任请求；请求保存在激活服务（A2 outgoing 保持 pending）；启动 B1 后其待处理列表出现 A2 请求，接受并信任后 A2 收到 accepted，双方连接 Online。 |
| S5b | 离线好友申请 | PASS。C 账号 Web 均未启动时 B1 发送好友申请；C2 启动后看到 incoming 并接受；B1 与 C1/C2 均看到 B-C 好友关系及设备列表。 |
| S6a | 分享码一次性与撤销 | PASS。B1 创建一次性分享码，D1 加入后建立 B-D 好友；D1 再次加入被拒（“分享码已被使用”）；B1 创建第二个分享码并主动撤销，D1 加入被拒（“分享码已撤销”）。 |
| S6b | 解绑旧 Key、旧 token 失效 | PASS。C1 解绑当前 Key C 后，`/api/account/status` 为未激活；解绑前复制的旧凭据目录执行 `gullix-init --account check` 失败（旧 token 失效）；C2 同账号 peers 从 1 变为 0，B 的 C 账号好友设备列表移除 C1（保留 C2）。 |
| S6c | 用新 Key 重新激活及 peers/好友更新 | PASS。C1 用临时 Key D 重新激活；C1 与 D1 peers 互见，C2 peers 不再含 C1；B 的 D 账号好友设备列表包含 D1 和 C1；C1 自动继承 D 账号与 B 的好友关系。 |
| S7 | 安全边界与泄漏扫描 | PASS。未受信 D1 对 A1/B1 的地址直连未建立 Online；D1 访问 B1 发布服务被拒绝；D1 对非好友 A1 发起信任请求被拒（“只能信任好友账号下的设备”）；Web 无会话 GET 返回 401、POST 缺 CSRF 返回 403；管理 API 无令牌返回 401；扫描 59 个 API/日志载荷，对管理 token、激活 Key、Web 口令、账号 token、分享码明文均为 0 泄漏。 |

### Windows 隔离节点验证（补充）

- PASS：临时 Key W（前缀 `GX1-475ed8b2`）激活临时 Windows 设备（公钥前缀 `e89c979921f3`）。
- PASS：临时核心连接真实灯塔，`/api/devices` 中灯塔状态 Online；`/api/account/status` 为 activated；`/api/overview` 核心可连接。
- PASS：关闭临时 Web 后临时核心（PID 1356）仍存活；重新启动 Web 后核心可连接且 PID 不变。
- 清理：临时核心/Web 已停止，临时目录已删除，临时 Key 已通过管理 API 吊销（revokedDevices=1，activeDevices 仍为 2，activeKeys 仍为 4）。

## 5. 自动化测试

在 BHF-b（应用本轮修复后的源码）运行：

```sh
cd /opt/build/gullix-lt/gullix-source/Gullix-core-main
/usr/local/go/bin/go test -count=1 ./...
GULLIX_TEST_BINARY=/opt/build/out/gullix-core-linux \
  /usr/local/go/bin/go test -count=1 -v ./integration \
  -run 'TestSameAccountAutoConnectWithoutClient|TestForwardAccessRulesRealCore'
```

结果：
- `go test ./...` 全部通过（包含 `core/jetty_nat`、`core/web`、`core/engine` 等）。
- 真实进程集成：`TestSameAccountAutoConnectWithoutClient` PASS（31.05s）；`TestForwardAccessRulesRealCore` PASS（0.93s）。

在本机运行：

```powershell
cd D:\project\gullix\gullix-windows
D:\software\flutter\bin\flutter.bat analyze
D:\software\flutter\bin\flutter.bat test --no-pub
cd D:\project\gullix\activation-server
node test.js
```

结果：
- Flutter analyze：No issues found；Flutter test：All tests passed（79 通过、6 个既有环境开关跳过）。
- activation-server：ALL TESTS PASSED（本轮未修改服务端代码）。

## 6. 清理结果与生产/E2E 后状态

### 临时资源

- 主 E2E 与 Windows 冒烟的临时 Key 均已通过管理 API 吊销：
  - 主 E2E：A `GX1-6d514039`、B `GX1-e7bd3bea`、C `GX1-fd2b6304`、D `GX1-abebaf01`；
  - Windows 冒烟：`GX1-475ed8b2`；
  - 早期原型/调试 Key：`GX1-ff40cefc`（已吊销）。
- 临时分享码 2 个全部撤销（`activeShareCodes=0`，`totalShareCodes=2` 均为 revoked）。
- 所有临时进程、端口、目录（BHF-b `/tmp/p2-e2e`、Windows `%TEMP%\gullix-p2-win-*`）已清除；临时 Web 二进制/脚本/令牌副本已删除。
- 本地隔离激活服务（端口 18788）已停止并删除临时 state/token。

### 生产激活服务管理状态（清理后）

- `activeDevices=2`：仅原有 `BHF`（公钥前缀 `ccfd0ccabbee`）与 `LT`（`da7f41e487cb`），无 active 测试设备。
- `activeKeys=4`：原有 4 把 Key 前缀 `GX1-28be221e`、`GX1-9628305e`、`GX1-46ffed28`、`GX1-e61bc017` 均保持 active。
- 测试带来的 retained 记录：`revokedKeys=6`（上述 5 个最终测试 Key + 1 个原型 Key）、`revokedDevices=11`、`totalDevices=13`、`accounts=10`、`friendships=4`（新增 A-B、B-C、B-D）、`pendingFriendRequests=0`、`pendingTrustRequests=0`、`auditEntries=19`。
- 说明：测试 Key 吊销后原测试设备均为 revoked；账号/好友/审计元数据按服务设计保留，未手工篡改 state.json。

### 生产服务健康

- `gullix-activation.service`：active；MainPID=533；ExecMainStartTimestamp / ActiveEnterTimestamp 仍为 `2026-12-19 14:53:49 CST`（未重启）。
- 127.0.0.1:8788 监听进程仍为 node PID 533。
- Nginx：active。
- `/opt/gullix-activation/server.js`（53,650 字节，mtime 1797653593）与 `admin-token`（65 字节，mtime 1797653618）未变。
- `state.json` 仅通过服务/管理 API 更新；未手工编辑。

### 本机 Windows 真实环境

- `C:\Program Files\Gullix` 文件指纹（83 个文件）在测试前后一致：`1dbb7171be1c8282949fe0c36312748ba85c52c41f7fd5fe6bb196d79121713a`。
- `%APPDATA%\Gullix` 文件指纹（11 个文件）在测试前后一致：`0d26e2736b26f29d0a5d032944edf2430fd9118061b89a93346c584203363854`。
- 未重启或改动本机正在运行的真实客户端/核心进程。

## 7. 未自动验证 / 需人工或独立验收的事项

- **TUN 实际数据面**：本轮未启用 TUN、未创建虚拟网卡或修改系统路由/防火墙；同 Key 与跨 Key 授权均通过真实核心的转发映射 TCP 数据面验证。TUN 需管理员权限及双机网络配置，留待人工/双机验收。
- **跨 Windows↔Linux 设备配对**：场景 1 的自动连接按题目允许使用两台隔离 Linux 节点完成；Windows 侧完成了隔离激活、核心连接真实灯塔、Web 关闭保持核心/重启附加的单项验证，未额外执行 Windows 与 Linux 之间的配对接入。
- **分享码过期**：已自动验证一次性使用与主动撤销；60 秒最短过期策略未等待实际过期时间验证。
- **拉黑/拒绝 5 分钟/接受一次等分支**：不在本轮必测清单内；由既有单元/集成测试覆盖，本轮 E2E 未逐项真实触发。
- **真实系统重启/登录注销、GUI 人工点击**：未重启 BHF-b，未做桌面 GUI 人工操作；Web/HTTP API 作为控制端完成自动验证。
- **生产 state 历史记录**：P2 结束时保留了 revoked 设备/Key、新增账号/好友关系与审计记录；P3 已通过新增管理清理 API 清除测试残留（见第 8 节），未手工编辑 state.json。

---

## 8. P3 收尾：管理端清理、严格 Key 模式与可信代理限流（2026-12-19）

### 8.1 部署与备份

- 部署前备份目录：`/opt/gullix-activation-backup-p3-20261219-185142`（目录 700，含部署前 `state.json`、`server.js`、`admin.html`、`admin-token`；`admin-token` 内容与部署后一致、未改动，未打印）。
- 新代码部署到 `/opt/gullix-activation/server.js`（74,204 字节）与 `admin.html`（33,160 字节），属主 `gullix-activation:gullix-activation`、权限 644。
- 新增 systemd drop-in `/etc/systemd/system/gullix-activation.service.d/10-p3.conf`：
  - `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=0`（严格模式，默认）
  - `GULLIX_TRUST_PROXY=1`
  - `GULLIX_TRUSTED_PROXIES=127.0.0.1,::1`
- 仅重启 `gullix-activation` 一次；未修改 Nginx 站点配置（现有 active.lt12138.top 站点已设置 `X-Real-IP $remote_addr` 与 `X-Forwarded-For $proxy_add_x_forwarded_for`），未重启 BHF-b 主机或灯塔，未改 admin-token。

### 8.2 新增管理端清理/安全能力

- 管理清理 API（均需 Bearer 管理令牌，返回最新 `overview`，操作写审计）：
  - `POST /api/admin/devices/delete`（`{id}` / `{publicKeyHash}` / `{publicKey}` / `{publicKeyPrefix}` 或 `{allRevoked:true}`）：删除已撤销设备记录；含 active 记录的单目标 409，批量跳过混合 active 组并返回 `skippedActive`。
  - `POST /api/admin/keys/delete`（`{hash}` / `{id}` / `{keyHash}` 或 `{allRevoked:true}`）：删除已撤销 Key；active 或关联 active 设备 409；已删除 Key 不会被后续保存复活。
  - `POST /api/admin/friends/delete`（`{friendId}`）：删除好友关系，双方好友/设备列表即时移除。
  - `POST /api/admin/friend-requests/delete`（`{requestId}` 或 `{allResolved:true}`）：删除已处理/过期/拒绝申请，pending 单删 409、批量跳过。
  - `GET /api/admin/trust-requests` 与 `POST /api/admin/trust-requests/delete`（`{requestId}` 或 `{allFinished:true}`）：列出/删除已结束信任请求，pending 单删 409、批量跳过；列表仅含设备公钥前缀。
  - `POST /api/admin/shares/delete`（`{shareId}` 或 `{allInactive:true}`）：删除已撤销/已过期分享码，仍有效单删 409、批量跳过。
  - `POST /api/admin/audit/trim`（`{keep:1..500}`）：显式裁剪最近 N 条审计（含本次 `audit.trim`），默认不自动清理；非法范围 400。
  - `GET /api/admin/friends` 补充 `friendId`/`requestId` 别名；`GET /api/admin/overview` 增加 `strictKeys`、`allowUnregisteredKeys`、`trustProxy`、`trustedProxyCount`。
- `admin.html` 增加对应危险操作按钮/行内删除按钮（均带确认对话框）、信任请求列表、审计裁剪表单与严格模式/可信代理状态展示；不嵌入管理令牌或明文 Key。

### 8.3 生产 P2/D1 残留清理结果（全部经管理 API，未手改 state.json）

清理前：`activeDevices=2`、`revokedDevices=11`、`totalDevices=13`、`accounts=10`、`activeKeys=4`、`revokedKeys=6`、`friendships=4`、`pendingFriendRequests=0`、`pendingTrustRequests=0`、`totalShareCodes=2（均 revoked）`、`auditEntries=19`。

通过新 API 清理：
- 已撤销设备：批量删除 9 个公钥哈希组、11 条设备记录（`deletedDevices=9, deletedRecords=11, skippedActive=0`）。
- 已撤销 Key：批量删除 6 条（A/B/C/D/Windows/原型测试 Key）。
- 测试好友关系：删除 3 条（`a543c43b77226b096f6e633f`、`6cdb107dc1826f846e9503cf`、`3d1c8943c694f4496f49042a`）；保留原有 `c73380eb12dd3f025c42384a`。
- 测试好友申请：删除 2 条已接受记录（`179c8526cfd0a881753c024a`、`6b89932c9a88f84b62cefdd1`）；保留原有已接受记录 `c96096d0b8cae34316ead0fe`。
- 测试信任请求：删除 2 条已接受记录（`f5399def804fa4c1be42cda4`、`e53719809c2e313e3a7d0caf`）；无 pending。
- 已撤销分享码：删除 2 条（`7612c6579c6d353fd74fb922`、`4fa9e56a13116a8286679ec4`）。

清理后最终状态：
- `activeDevices=2`（BHF、LT）、`revokedDevices=0`、`totalDevices=2`
- `accounts=2`
- `activeKeys=4`（`GX1-28be221e`、`GX1-9628305e`、`GX1-46ffed28`、`GX1-e61bc017`）、`revokedKeys=0`、`totalKeys=4`
- `friendships=1`（原有关系）、原好友申请 1 条保留；`pendingFriendRequests=0`、`pendingTrustRequests=0`
- `activeShareCodes=0`、`revokedShareCodes=0`、`totalShareCodes=0`、`blocks=0`
- 清理操作后 `auditEntries=30`（保留审计，包含 `device.delete`、`key.delete`、`friend.delete`、`friend_request.delete`、`trust_request.delete`、`share.delete` 动作）；后续 HTTPS 管理员登录验证后为 31 条；未在 production 调用审计裁剪。
- 原 BHF 设备（Windows 真实数据）清理前后 `gullix-init --account check`（`GULLIX_PORTAL_URL=https://active.lt12138.top`）均 **exit 0**：name `BHF`、username `self-e61bc017`、公钥前缀 `ccfd0ccabbee`、激活时间显示 `12/18/2026 07:36:45` 一致；真实客户端未受影响。
- 原 4 把 active Key 保持 active；管理后台可查看且不含明文 Key/token（页面与 API 检查通过）。

### 8.4 严格 Key 模式与可信代理限流的生产验证

- **严格模式**：使用随机生成、未登记的 `GX1-...` Key 对生产服务执行 challenge（200，语法检查）→ activate（**403**，错误 `该激活 Key 未在管理员后台登记，无法激活`）；管理 API 确认 `state.keys` 未新增该 Key 哈希、设备数未变、总览保持 `activeDevices=2/activeKeys=4/revokedDevices=0/revokedKeys=0`。既有 4 把 active Key 继续有效；管理员新建 Key 立即可用（自动化测试覆盖）；已吊销 Key 与解绑后重新激活语义由测试覆盖。
- **可信代理限流**：直接向生产 127.0.0.1:8788（受信回环代理）发送真实请求：
  - 携带 `X-Real-IP: 203.0.113.10` + `X-Forwarded-For: 198.51.100.1, 203.0.113.20`：前 300 次返回 400，第 301 次返回 **429**。
  - 改带 `X-Real-IP: 203.0.113.20`（相同 XFF 末跳交换）：仍返回 400，证明优先使用 `X-Real-IP` 且不同客户端桶独立。
  - 仅带 `X-Forwarded-For`，变化伪造前置跳、固定末跳 `203.0.113.30`：同样 300 次后 429（前置伪造不能绕过）；更换末跳 `203.0.113.31` 返回 400。
  - 经真实 HTTPS/Nginx 执行一次 `/api/admin/login` 返回 200，最新 `admin.login` 审计 `ip` 非回环地址（未为 127.0.0.1/::1），证明 Nginx 代理头链路生效。
- 管理页 `GET /admin/` 200，包含新增清理按钮文案，不含管理令牌或完整 `GX1-` Key。

### 8.5 自动化测试（P3）

在本地 `activation-server` 运行：
```sh
node --check server.js
node --check test.js
node test.js
```
结果：`ALL TESTS PASSED`。新增/更新覆盖：
- 清理 API：Bearer 认证（未认证 401）、设备/Key 单删与批量删除、active/混合组 409、缺失 404、批量幂等 200、Key 删除不复活、好友关系删除与双方列表更新、好友申请 pending 409/已处理删除、信任请求列表仅前缀、pending 409/已结束删除、分享码 active 409/已撤销与过期删除、审计裁剪 keep 1..500 与操作审计、所有删除动作审计且不含完整公钥/Key/token/分享码。
- 严格 Key 模式：既有 active 登记 Key、管理员新建 Key、未登记 403 且不写 state、已吊销 403、解绑后重新激活仍强制登记、兼容开关 `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=1`。
- 可信代理：未启用时伪造 X-Real-IP/XFF 无效；启用且回环可信时按 X-Real-IP/ XFF 最后一跳分别限速、不同客户端互不影响、前置伪造不绕过、X-Real-IP 优先、token/publicKey 优先级不变、审计记录解析后 IP、非可信代理头被忽略。
- 原有激活/好友/分享/信任/解绑/管理/迁移/限流测试全部通过（主测试通过显式兼容开关保持旧随机 Key 流程，并保留严格模式独立测试）。

部署后服务健康：`gullix-activation` active（MainPID 28218，ActiveEnterTimestamp `2026-12-19 18:51:55 CST`），127.0.0.1:8788 由 node 28218 监听；`nginx` active；`admin-token` 大小/mtime 与备份哈希不变；部署前文件备份保留于上述备份目录；无临时测试进程/端口。

### 8.6 P3 已知限制

- **Nginx 前置 Cloudflare**：当前 active 站点只设置 `X-Real-IP $remote_addr` 与 `X-Forwarded-For $proxy_add_x_forwarded_for`，未配置 Nginx `real_ip_header`。若 active.lt12138.top 经 Cloudflare 代理，Nginx 看到的 `$remote_addr` 是 Cloudflare 回源地址，本服务据此做 IP 桶时是“按 Cloudflare 回源段限流”而非终端客户端 IP；若需按终端客户端限流，应在 Nginx 配置 Cloudflare 可信段与 `real_ip_header CF-Connecting-IP`（本轮按要求未改 Nginx 站点）。
- **严格模式 challenge 行为**：`/api/device/challenge` 仍只校验 Key 格式并返回 200，以保证客户端既有流程；真正的登记/吊销校验在 activate 返回 403，且不会产生任何 state 写入。
- **审计不自动清空**：P3 生产清理保留全部审计（31 条）；`audit/trim` 仅在自动化测试中使用，未在 production 执行裁剪。
- **TUN、真实系统重启、跨平台配对等**：同第 7 节，P3 未涉及。
