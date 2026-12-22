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

---

## 9. P4 Phase 1：OpenWrt/Linux 局域网网关部署包与转发/防火墙验证（2026-12-19）

范围：OpenWrt/Linux 网关 Phase 1（`deploy/openwrt/` 部署包、procd 服务、fw4/nftables 转发/MSS、Linux 客户端静态路由辅助、打包脚本、文档）；不做 macOS，不做自动子网路由通告 Phase 2，不改激活服务/灯塔/Flutter/Windows 客户端/安装包。基线提交 `bfc3f5f`。

### 9.1 修改/新增文件

- `gullix-source/Gullix-core-main/tun/OpenTun_linux.go`：最小修复 Linux TUN 接口命名（见 9.2）。
- `gullix-source/Gullix-core-main/tun/open_tun_linux_test.go`：新增 `TestLinuxTunInterfaceName` 单元测试。
- `gullix-source/Gullix-core-main/deploy/openwrt/install.sh`：OpenWrt/Linux 网关安装/更新/卸载脚本（POSIX sh/BusyBox ash 兼容）。
- `gullix-source/Gullix-core-main/deploy/openwrt/gullix-core.init`、`gullix-web.init`：procd 服务模板（核心与可选 Web 独立）。
- `gullix-source/Gullix-core-main/deploy/openwrt/gullix-gateway.nft`：网关 nftables 模板（fw4 片段 / 普通 Linux 独立表，可选 masquerade）。
- `gullix-source/Gullix-core-main/deploy/openwrt/client-route.sh`：Linux 客户端 A 静态路由辅助（add/del/show，参数化网段/网关虚拟 IP/TUN 接口）。
- `gullix-source/Gullix-core-main/deploy/openwrt/build-package.sh`：生成 `Gullix-Gateway-<ver>-openwrt-<arch>.tar.gz`。
- `gullix-source/Gullix-core-main/deploy/openwrt/README.md`：安装、依赖、procd、防火墙、MSS、客户端 A 路由、普通 Linux、卸载升级、测试记录与已知限制。
- `docs/FRIEND_TRUST_DESIGN.md` 第 16 章：标记 Phase 1 实现范围、修正 TUN 接口命名/防火墙实现描述、标注 Phase 2 未实现项。
- `docs/END_TO_END_VERIFICATION.md`：本节。

### 9.2 发现并修复的网关缺陷：Linux TUN 接口实际为内核默认 `tunN`

**现象**：实际核心代码 `OpenTun` 未把逻辑名传给 `water.Config.Name`，Linux 上虽然传入 `gx-<32位hex>.gullix`（且该名字超过 `IFNAMSIZ` 15 字符限制），内核创建出的实际接口是 `tun0`/`tun1` 等顺序名。修复前在 BHF-b 隔离 network namespace 的真实探针输出：`TUN_NAME=tun0`。这会让网关 nft 规则无法安全地只匹配 Gullix 接口（`tun*` 会误匹配其他 TUN 软件，`gx-*` 则完全不匹配）。

**修复**（`tun/OpenTun_linux.go`，Linux-only 构建标签，不涉及 Windows/macOS）：
- 新增 `linuxTunInterfaceName(logicalName)`：空名字保持空（测试仍用内核默认）；长度 ≤15 保持原样；`gx-<32hex>.gullix` 映射为 `gx-<前12位hex>`（15 字符）；其他超长名字映射为 `gx-<12位sha256前缀>`。
- `OpenTun` 设置 `water.Config.Name` 并仅清理映射后的接口名；路由/IP/MTU 仍用实际设备名。
- `/etc/hosts` 别名逻辑名（`gx-<32hex>.gullix`）保持不变；核心虚拟池/分配逻辑不变。
- 新增单元测试 `TestLinuxTunInterfaceName`（空名、≤15 名、peer 名映射、超长哈希名唯一性、15 字符边界）。
- 修复后同一真实探针输出：`TUN_NAME=gx-0123456789ab`；隔离端到端测试中实际核心接口名为 `gx-bf19979e9bb1`（A）与 `gx-7462787aaeb1`（B），防火墙规则用 `gx-*` 通配匹配成功。
- 影响：仅 Linux 核心二进制；已重建 `/opt/build/out/gullix-core-linux`。Windows 核心不包含该文件、无需重建；用户数据/激活格式/协议不受影响。

### 9.3 安装脚本 / procd / 防火墙 / 打包验证（BHF-b 临时 staging，不触碰生产）

- `sh -n`（dash）与 `busybox sh -n`（BusyBox ash）对 `install.sh`、`client-route.sh`、`build-package.sh`、`gullix-core.init`、`gullix-web.init` 全部通过；`install.sh --help` 正常。
- procd 结构检查：`gullix-core.init` 含 `USE_PROCD=1`、`procd_open_instance`、命令 `gullix-core --data-dir <DATA_DIR> --no-pause`、无 `--managed`、`respawn 3600 5 10`、stdout/stderr 1；`gullix-web.init` 含回环 `127.0.0.1:8787`、`--no-core-autostart`、口令文件校验，无核心生命周期管理。
- 用真实 `gullix-core-linux`/`gullix-init-linux`/`gullix-web-linux`/`gullix-tui-linux` 与模拟 OpenWrt staging root（`--root`）验证（BusyBox ash 执行）：
  - OpenWrt 安装成功：`/etc/init.d/gullix-core` 755、`gullix-web` 755、二进制 755、`/etc/nftables.d/gullix-gateway.nft` 644（fw4 链片段，无 table 包装）、`/etc/sysctl.d/99-gullix-gateway.conf` 含 `net.ipv4.ip_forward=1`、Web 口令文件 600、身份初始化成功；
  - 默认无 masquerade 链；更新安装保留 `core.ini` 与 Web 口令（`cmp` 一致）、新 LAN CIDR 生效、旧 CIDR 移除、备份目录累积；
  - 缺少 `--lan-cidr` 且 `--gateway` 时明确失败；用 `/bin/sh` 冒充静态二进制的动态 ELF 被拒绝（含 `PT_INTERP` 检查）；
  - `--uninstall` 移除二进制/init 脚本/nft/sysctl/配置并保留数据目录；`--uninstall --purge-data` 删除数据目录；
  - 非 OpenWrt（`--platform linux`）安装：procd 模板只写 `/etc/gullix/procd/`，不写 `/etc/init.d`，生成独立 `table inet gullix_gateway { ... }` 表与 sysctl 文件；`--masquerade` 生成 `gullix_gateway_srcnat` 链；`--no-gateway` 更新移除 nft/sysctl 文件；渲染结果通过 `nft -c -f` 语法校验；
  - `build-package.sh` 生成包并列出内容（gullix-core/init/web/tui、install.sh、client-route.sh、build-package.sh、init 脚本、nft 模板、README）；解压后在无 `--bundle` 参数下 staging OpenWrt 安装/卸载成功。
- fw4 机制核对：fetch OpenWrt firewall4 上游 `ruleset.uc` 确认在 `table inet fw4` 内执行 `include "/etc/nftables.d/*.nft"`，因此网关 nft 文件作为链片段自动加载，无需改 `/etc/config/firewall`；未在真实 OpenWrt 固件上执行 `fw4 reload`（见 9.6）。

### 9.4 BHF-b 真实 network namespace 拓扑验证（A → B → C）

环境：BHF-b（Ubuntu 22.04，root，独立 network namespaces p4gwa/p4gwb/p4gwc/p4gwd 与 veth/br-lan；不触碰生产端口/服务/state）。A、B 各用独立临时数据目录与随机高位端口运行真实 `gullix-core-linux`（含 9.2 修复）与 `gullix-web-linux`（`--no-core-autostart`）；B 的防火墙由 `install.sh --root <staging> --platform linux ...` 渲染出的真实 nft 文件在 p4gwb 内 `nft -f` 加载。未连接生产激活服务/灯塔，使用临时身份 + Web 手动信任 + 显式 `tun.join` 权限；核心通过 private mount namespace 绑定临时 `/etc/hosts`，确保不写 BHF-b 主机文件。

| 验证项 | 结果 |
| --- | --- |
| 真实核心 TUN 命名 | A `gx-bf19979e9bb1`、B `gx-7462787aaeb1`（均符合 `gx-<12hex>`）；核心两端的 `10.240.0.0/24 dev gx-*` 路由存在 |
| 虚拟 IP 角色 | 最终轮 A=`10.240.0.2`、B=`10.240.0.1`；此前多轮也出现 A=`10.240.0.1`、B=`10.240.0.2`（核心按公钥顺序决定发起/分配角色）；客户端路由均以实际 B TUN IP 设置并成功 |
| Linux 客户端路由助手 | `client-route.sh add --lan-cidr 192.168.2.0/24 --gateway-ip <B_TUN_IP>` 成功自动选择唯一 `gx-*` 接口；重复 add 幂等；show 输出路由；del 清理成功 |
| A ping C | exit 0，`3 packets transmitted, 3 received, 0% packet loss` |
| A → C TCP 大传输 | 下载 512 KiB 成功（`BYTES=524288`） |
| MSS clamping（AF_PACKET 抓包） | C 入向 SYN MSS `1360`；C 出向 SYN-ACK MSS `1460`；经 B 后 A 入向 SYN-ACK MSS `1360`、B 出向 SYN-ACK MSS `1360`（双向 clamp 生效） |
| 默认无 NAT | C 的 HTTP 服务端观察到的源 IP 为 A 的实际 TUN IP（最终轮 `10.240.0.2`），B 未做源 NAT |
| 不转发 WAN/非配置接口 | A 临时路由 `198.51.100.0/24` 经 B TUN 后 ping B 的 WAN 侧目标 `198.51.100.1`：exit 1，`2 packets transmitted, 0 received, 100% packet loss`（`iifname "gx-*" drop` 生效）；临时路由已删除 |
| Web 与核心独立 | 停止 Web A 后 core A 仍存活且转发 ping 仍成功；重启 Web A 并重新登录后正常；Web 模板使用 `--no-core-autostart` |
| 接口名变化/通配 | 运行中将 B 的 TUN 重命名为 `gx-aaaaaaaaaaaa` 后 A ping C 仍 exit 0；恢复原名正常 |
| TUN 关闭清理 | Web 关闭双方 TUN 后 A/B `gx-*` 接口消失、两端核心 `10.240.*` 路由消失、A 客户端 LAN 路由自动消失；B 的 nft 规则仍加载且含 `gx-*` |
| TUN 重建恢复 | 重新开启双方 TUN 后接口/核心路由重建，A 重新 `client-route.sh add` 后 ping C exit 0 |
| B 核心重启恢复 | 停止并重启 B 核心进程（同数据目录），重连后 TUN 重建、nft 静态规则仍加载并匹配、A 加回路由后 ping C exit 0 |
| 核心停止清理 | 停止核心后双方 TUN 接口与核心虚拟网段路由消失；B nft 规则仍保留在命名空间内（无接口匹配时不产生转发） |
| 隔离与主机安全 | `hostEtcHostsUnchanged=true`（BHF-b `/etc/hosts` 未被修改）；`netnsCleaned=true`；测试日志/临时目录删除 |

### 9.5 Go / 脚本测试结果

- `gofmt -l tun`：无输出（已格式化）。
- `/usr/local/go/bin/go test -count=1 ./tun`：`ok core/tun 0.006s`（含新增 `TestLinuxTunInterfaceName`）。
- `/usr/local/go/bin/go test -count=1 ./...`：全部通过（core、account、desktopinit、devicename、engine、integration、jetty_nat、load、tui、tun、tun/tunnel、version、web 等）。
- 重建 `CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -o /opt/build/out/gullix-core-linux .` 成功。
- 所有 shell 脚本通过 `sh -n` 与 `busybox sh -n`；staging、包构建、nft 语法、真实 namespace 拓扑测试全部 PASS（见 9.3/9.4）。

### 9.6 已知限制 / 未实测项

- **真实 OpenWrt 硬件未实测**：当前无真实 OpenWrt 设备；procd 的 `/etc/init.d/gullix-core enable/restart`、`rc_procd`、`logread`、真实 BusyBox 固件差异与 `fw4 reload` 需在真实路由器上按 `deploy/openwrt/README.md` 第 7 节复验。已验证脚本语法（ash/BusyBox）、staging 文件生成/权限/更新/卸载、fw4 上游 include 机制与 nft 语法。
- **普通 Linux 服务管理**：安装脚本检测非 OpenWrt 后只生成 procd 参考模板/独立 nft 表/sysctl 文件并给出提示，不自动配置 systemd/nft 加载（需管理员按文档配置）。
- **Windows 客户端路由**：文档给出 `route add` / `New-NetRoute` 命令与持久化/接口变化注意事项；未在主机上实际执行路由修改以避免影响本机网络；未修改 Windows 客户端/安装包。
- **Phase 2/后续未实现（P4 时点）**：自动子网路由通告与 Windows GUI 管理已在 P5（第 10 节）实现；出口节点/全局流量模式、opkg Makefile/UCI 页面、macOS 仍未实现。
- **虚拟 IP 角色**：核心按公钥顺序决定哪一侧为分配方（`.1`）；网关 B 可能是 `.1` 或 `.2`，客户端必须读取 B 的实际 TUN 虚拟 IP，不能硬编码。
- **BHF-b 现有 tcpdump 不可用**（环境自带 32 位 MIPS 二进制/旧 libpcap 无法正常抓包），MSS 改用隔离命名空间内 Python AF_PACKET 原始套接字采集；抓包逻辑与结果见 9.4。
- **生产服务/灯塔/现有设备数据**：P4 未重启、停止或修改 `gullix-activation`（8788）、Nginx、生产灯塔、生产 state 或本机真实 Windows 用户数据；测试全部在临时数据目录/network namespace 内进行。

---

## 10. P5 Phase 2：自动子网路由、按设备授权与 Web/Windows UI（2026-12-19）

范围：OpenWrt/Linux 网关 Phase 2——自动子网路由通告、客户端自动安装/清理路由、按对端+CIDR 授权、Linux Web 与 Windows Flutter 入口；不做 macOS，不改激活服务/灯塔/生产 Nginx。基线提交 `0d56338`。

### 10.1 修改/新增文件

**核心 Go**
- `core_grpc/core_api.proto` 及生成文件 `core_api.pb.go`/`core_api_grpc.pb.go`（以及同步的 `web-console/core_api.proto`）：新增 `PeerAdvertisedRoute`、`RouteSettings`、`RouteStatusEntry`、`RouteStatusResponse`，扩展 `GetPeerPermissionsResponse`（Routes/AccountPeer），新增 RPC `GetRouteSettings`/`SetRouteSettings`/`GetRouteStatus`。
- `jetty_nat/lan_routes_config.go`（新）：LAN CIDR 规范化/校验、gateway-settings.json 读写（默认 auto_route=true）、per-peer 授权字段规范化、`SetLANRoutePermission`/`AllowsLANRoute`/`IsAccountPeer`、CIDR 重叠工具。
- `jetty_nat/route_manager.go`（新）：网关共享网段配置、`AdvertiseRoutes`/`RequestRoutes` 生成与处理、客户端自动路由安装/清理/冲突检测/路由归属、`OnPeerTunActivated`/`OnPeerTunClosed`/`OnPeerOffline`/`Shutdown`、`PeerRoutes`/`RouteStatus`/`LocalTunStatus`。
- `jetty_nat/permissions.go`、`forward_permissions.go`：`PeerPermission` 新增 `allow_lan_routes`/`deny_lan_routes`（旧 JSON 兼容）；权限加载规范化；`EnforcePeerPermissions` 触发路由重评估。
- `jetty_nat/JettyNatInfo.go`、`grpc_handler.go`、`tun_settings.go`、`msgHandler.go`、`NatInfoManager.go`、`NatInfoConfig.go`：TUN 记录本地/远端 IP；TUN 激活/关闭/停止/离线/关闭连接/配置重载钩子；路由消息处理；管理器初始化/关闭路由清理。
- `tun/managed_routes.go`、`managed_routes_linux.go`、`managed_routes_windows.go`、`managed_routes_other.go`、`managed_routes_interfaces.go`、`managed_routes_parse.go`（新）：Linux `ip -4 route` 与 Windows 非持久 `netsh ... store=active` 命令构建/执行、路由表解析、接口网段列举。
- `engine/desktop_rpc.go`：权限 `lan.route` 设置、GetPeerPermissions 返回 Routes/AccountPeer/已授权网段 grants、路由设置/状态 RPC。
- `web/core.go`、`web/handlers.go`、`web/routes.go`（新）：权限详情（grants/routes/accountPeer）、`GET /api/routes`、`POST /api/routes/settings`、OpenWrt `gateway.conf` 的 `LAN_CIDR` 尽力同步（多网段时不改并告警）。
- `web/static/app.js`：设置页“局域网网关与自动路由”面板（自动路由开关、共享 LAN CIDR 增删、对端路由状态/冲突/错误、刷新并重新通告）；设备权限弹窗“对端共享局域网路由”逐网段允许开关；全部操作经认证+CSRF，错误提示。
- `deploy/openwrt/install.sh`、`deploy/openwrt/README.md`：`--gateway --lan-cidr` 同步写入 `gateway-settings.json`（保留 auto_route），`--no-gateway`/`--uninstall` 清空共享网段；README 增加 Phase 2 配置/权限/安全/UI/验证说明。

**Flutter/Windows**
- `gullix-windows/lib/generated/core_grpc/*`：由更新后的 proto 重新生成。
- `lib/core/models.dart`、`gateway_native.dart`、`gateway_demo.dart`：`PeerAdvertisedRoute`、`CoreRouteStatus` 模型与 `peerRoutes`/`routeStatus`/`setAutoRoute` 实现。
- `lib/ui/peer_permissions.dart`、`lib/ui/pages.dart`：设备权限弹窗增加对端共享局域网路由列表与逐网段开关；设置页增加自动路由总开关、对端路由状态/错误提示。
- `test/peer_permissions_test.dart`：新增跨账号共享 LAN 路由默认拒绝与逐网段授权切换测试。

### 10.2 设计与兼容性要点

- **网关共享网段**：`<data-dir>/config/gateway-settings.json` 字段 `shared_lans`（最多 8 条、规范化、不允许重叠/重复）与 `auto_route`（默认 true，缺失时默认 true）。拒绝 `0.0.0.0/0`、`0.0.0.0/8`、回环、链路本地、组播、保留和 `10.240.0.0/16` TUN 重叠网段。安装脚本 staging 验证：`--gateway --lan-cidr` 写入核心配置；更新为新 CIDR 时保留用户 `auto_route=false`；`--no-gateway` 与 `--uninstall` 清空 `shared_lans` 且保留 `auto_route`（卸载默认保留数据目录）。
- **通告协议**：复用现有已认证节点控制流 gRPC，新增 `AdvertiseRoutes`/`RequestRoutes` JSON 控制消息，载荷 `{version, gateway_ip, shared_lans}`。TUN 建立后双方发送自身通告并请求对端通告；仅对在线/已认证/已授权 `tun.join` 且 TUN 激活的对端发送；TUN 关闭/共享网段清空/权限撤销时发送空通告撤回，对端离线时本端直接清理。旧版本对端对未知消息类型返回失败但不影响连接，新版本忽略发送失败（不自动安装路由，仍可手工路由）。
- **客户端授权**：同激活 Key 默认逐网段允许（需 `tun.join`；可逐网段写入 `deny_lan_routes` 拒绝）；跨 Key/手动信任默认拒绝，需逐网段 `allow_lan_routes` 且 `tun.join` 已授权；`auto_route` 总开关默认开。权限经 `config/peer-permissions.json` 持久化，旧文件无新字段可正常加载；gRPC `SetPeerPermission` 使用 `Capability="lan.route", Network=<CIDR>`。
- **路由归属/清理/冲突**：核心只在内存中记录自己安装的路由（peer pubkey + CIDR + gateway + interface），只删除这些路由；启动/清理不删除外部路由。与本机接口网段、现有系统路由（忽略默认路由与自身已管理路由）、其他对端已管理路由重叠时拒绝安装并报告 `conflict`（带具体重叠来源）；无效/保留/TUN 重叠通告项被过滤；不安装默认路由、不做 DNS/DHCP/WAN 出口。对端离线/断开、TUN 关闭、权限撤销、解除信任、网段撤回、核心停止、auto_route 关闭均自动清理。
- **角色无关**：路由下一跳/网关使用实际对端 TUN 虚拟 IP（`.1`/`.2` 由核心按公钥顺序决定），不依赖固定接口名（`gx-*`）。

### 10.3 Go / 脚本测试结果

- BHF-b `gofmt` 格式化；`/usr/local/go/bin/go test -count=1 ./...` **全部通过**（core、account、desktopinit、devicename、engine、integration、jetty_nat、load、tui、tun、tun/tunnel、version、web、core_grpc）。
- 新增/扩展 Go 测试覆盖：
  - `jetty_nat/lan_routes_test.go`：CIDR 校验/规范化、拒绝非法/默认/回环/链路本地/组播/保留/TUN 重叠/重复/重叠/超 8 条；settings 默认/持久化/旧文件默认 auto_route=true/invalid 不落盘；同账号默认允许/逐 CIDR 拒绝、跨账号默认拒绝/显式授予/撤销、`tun.join` 必需、旧权限文件兼容/持久化。
  - `jetty_nat/route_manager_test.go`：同账号/跨账号通告安装、幂等、更新替换、空通告清理、撤权/TUN 权限撤销清理、auto_route 开关、冲突（本机接口/系统路由/其他对端）与冲突解除后重新安装、TUN 关闭/对端离线/Shutdown 清理且不误删外部路由、无效网段过滤、网关 IP 不匹配拒绝、TUN 未开启/未激活忽略、通告载荷（GatewayIP/SharedLANs）与撤回、TUN 关闭发送空通告。
  - `tun/managed_routes_test.go`：Linux/Windows 路由命令生成、非法输入拒绝、Linux `ip route` 解析、Windows `route print -4` 解析。
  - `engine/routes_rpc_test.go`：`lan.route` 参数校验、`tun.join` + `lan.route` 组合、GetPeerPermissions 返回 lan.route grants/AccountPeer、路由设置默认/非法 CIDR 拒绝。
  - `web/server_test.go`/`routes_test.go`：权限详情 routes/accountPeer、`lan.route` 请求转发与参数校验、`GET/POST /api/routes`、非法 CIDR、OpenWrt `gateway.conf` 单网段同步/多网段告警不改写/清空同步。
- 脚本：`sh -n` 与 `busybox sh -n` 通过 `install.sh`（含 Phase 2 sync）；staging 生命周期测试通过：初始 `shared_lans=[192.168.2.0/24]`、`auto_route=true` → 用户设 false 后更新 `192.168.9.0/24` 保留 false → `--no-gateway` 清空 shared_lans 保留 false → `--uninstall` 保留数据目录并维持 `shared_lans=[]/auto_route=false`。

### 10.4 BHF-b 真实 network namespace P5 验证（自动路由）

环境同 P4：BHF-b（Ubuntu 22.04，root，独立 netns p5gwa/b/c/d + veth/br-lan），真实 `gullix-core-linux`（含 Phase 2）与重新构建的 `gullix-web-linux`；未连接生产激活/灯塔，临时身份 + Web 手动信任 + 显式 `tun.join`（跨账号场景）；B 的 nft 由 `install.sh --root <staging> --platform linux --gateway --lan-cidr ...` 渲染并加载（同时验证 staging 生成 `gateway-settings.json`：`shared_lans=[192.168.2.0/24]`、`auto_route=true`）；核心用 private mount namespace 隔离 `/etc/hosts`。

| 验证项 | 结果 |
| --- | --- |
| 网关 Web 设置共享网段 | B `POST /api/routes/settings {sharedLans:["192.168.2.0/24"],autoRoute:true}` 200；B 数据目录 `config/gateway-settings.json` 写入 `{"shared_lans":["192.168.2.0/24"],"auto_route":true}`；响应 settings 正确 |
| 跨账号默认拒绝 | A 无 `lan.route` 授权时收到 B 通告：A `/api/routes` 对该网段 `authorized=false, installed=false, state="denied", detail="未授权访问该局域网网段"`；OS 无 `192.168.2.0/24` 路由；ping C 失败（exit 2） |
| 显式授权后自动安装 | A `POST /api/devices/permissions {capability:"lan.route",network:"192.168.2.0/24"}` 200；无需手工路由，OS 自动出现 `192.168.2.0/24 via <B_TUN_IP> dev gx-*`（最终轮 TUN A=`gx-a125b6d7f96c`/10.240.0.2、B=`gx-7d0f90fddf6b`/10.240.0.1）；状态 `authorized=true, installed=true, state="installed"`；ping C 3/3 0% 丢包；TCP 下载 512 KiB 成功；C 观察源 IP 为 A 的 TUN IP（无 NAT） |
| 撤销授权清理 | A 撤销该 `lan.route`：路由状态变 `denied`、OS 路由删除、ping C 失败（exit 2）；重新授权后自动恢复安装 |
| 自动路由总开关 | A `POST /api/routes/settings {autoRoute:false}`：自动路由删除、状态 `disabled`、ping 失败；改回 true：按已通告网段自动重新安装 |
| 冲突拒绝 | A 预置外部路由 `192.168.99.0/24 dev vAB` 并授权该 CIDR；B 通告 `[192.168.2.0/24, 192.168.99.0/24]`：A `192.168.99.0/24` 状态 `conflict`（detail `与系统现有路由 192.168.99.0/24 重叠`），未安装 TUN 路由（原外部路由保留），有效的 `192.168.2.0/24` 仍 installed；B 移除该网段后状态/外路由清理 |
| 非法网段拒绝 | B `POST /api/routes/settings` 提交 `0.0.0.0/0` → HTTP 400，`10.240.0.0/24` → HTTP 400；配置未被写入 |
| 网关配置移除/恢复 | B 清空 `sharedLans` → 空通告/撤回，A 自动路由删除；B 重新添加 → A 自动路由恢复 |
| 网关 TUN 关闭/开启 | B 关闭 TUN → TUN/路由清理；重新开启（必要时重连）后 TUN 重建、A 自动路由恢复（无需手工 `ip route`） |
| 断开/重连 | A 断开对端 → A TUN 自动路由清理；重连 A→B、启用双方 TUN 后自动路由恢复 |
| 默认路由/WAN | A 路由表中无默认路由；ping B 的 WAN 侧目标 198.51.100.1 失败（无默认/自动 WAN 路由） |
| 核心停止清理 | 停止 A/B 核心后 TUN 接口与自动路由消失；B nft 规则保留（无匹配接口不转发） |
| 隔离 | `hostEtcHostsUnchanged=true`、`netnsCleaned=true`；临时目录/进程/端口清理；生产服务未触碰 |

### 10.5 Flutter / Windows 验证与构建

- `dart analyze --fatal-infos`：通过（No issues found）；`flutter test --no-pub`：**80 passed / 6 skipped**（新增 `advertised LAN routes are denied by default and toggle lan.route grant` 通过）。
- Windows core：BHF-b 交叉编译（`CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -o ... .`）成功，更新 `gullix-windows/runtime/gullix-core.exe`（gitignored，不提交）。
- Windows 客户端：`flutter build windows --release --no-pub --dart-define=GULLIX_VERSION=26.3.0` 成功；`build-windows.ps1 -ReuseRelease -InstallerCompiler 'D:\software\Inno Setup 6\ISCC.exe'` 成功重打包：
  - `dist/Gullix-26.3.0-windows-amd64.zip`
  - `dist/Gullix-26.3.0-windows-amd64-Setup.exe`
  - `dist/Gullix-Windows-amd64-Setup.exe` / `dist/Gullix-Windows-Setup.exe`
  - zip/安装包包含新的 `runtime/gullix-core.exe`（P5 交叉编译产物）与新 Flutter app；未运行安装器，未改已安装的 `C:\Program Files\Gullix` 与真实 `%APPDATA%\Gullix` 用户数据。
- **Windows 真实 TUN/路由冒烟未执行**：当前会话 `ADMIN=False`（非管理员），无法创建 Wintun 适配器/修改系统路由而不干扰主机；Go 侧 Windows 路由命令生成与 `route print` 解析已由单测覆盖。手工验证步骤：以管理员运行便携版，使用隔离临时数据目录/端口，与真实/隔离对端建立 TUN，在设备权限允许 LAN 路由后检查 `route print -4` 出现经 Gullix TUN 的 CIDR 路由、访问对端 LAN 成功，断开/关闭 TUN 后路由消失；不要在现有真实用户数据上覆盖测试。

### 10.6 清理与生产未受影响

- 本机/BHF-b 的 P5 临时文件（`/tmp/p5*`、本地 `p5tools`/P5 临时脚本/tar）已清理；P5 测试 netns、进程、端口已清理；未触碰生产 `gullix-activation`（8788，MainPID 28218）、Nginx、生产灯塔、生产 state/admin-token。
- Flutter 构建工具生成的无关平台插件注册文件（linux/macos/windows generated_plugin_registrant 等）在提交前还原，不纳入本次提交；Flutter 生成的 proto 文件（core_api.pb*.dart）为本次功能所需并提交。
- 最终提交与工作区状态见交付报告；不包含真实 Key/token/口令、日志、zip。

### 10.7 已知限制 / 未完成项

- 真实 OpenWrt 硬件与真实固件 procd/fw4 reload 未实测；OpenWrt nft 仍按 Phase 1 单一 `LAN_CIDR` 放行，Web 配置多个共享 LAN 时需用 `install.sh --gateway --lan-cidr` 更新防火墙（Web 对多网段只告警、不自动改 nft）。
- 真实 Windows↔OpenWrt 双机全流程、Windows 真实 Wintun/路由冒烟因非管理员未实测；已构建新版 zip/Setup。
- 未用旧版本核心二进制做双端兼容实测；控制消息兼容策略为未知类型返回失败、发送端忽略错误，旧版本仍可手工路由。
- 同账号默认允许由 Go 单测覆盖；真实 netns 使用跨账号手动信任 + `tun.join` + `lan.route` 授权验证（未在本轮启动隔离账户服务构造同账号真实连接）。
- 未实现：出口节点/全流量 WAN、NAT 产品化、DNS/DHCP、自动网段发现、host 级客户端访问控制、TUI 专用路由面板、opkg Makefile/UCI 页面、macOS。
- `auto_route` 关闭或手动路由模式仍兼容 `client-route.sh`/`route add`；自动路由管理器不会覆盖已有外部路由，冲突在 Web/客户端状态中显示；Windows 路由采用非持久 `store=active`，核心/接口清理时移除，重启后依赖自动重新通告恢复。

## 11. P6 OpenWrt 产品化收尾验证

### 11.1 实现范围

- OpenWrt 多共享 LAN：`install.sh` 支持重复 `--lan-cidr` 与 `--lan-cidrs`（最多 8 条、规范化/拒绝默认、保留、TUN 10.240.0.0/16 重叠、重复/互相重叠）；`gateway-settings.json` 的 `shared_lans`、UCI `list shared_lan` 与 nft 匿名集合 `ip daddr { ... }` 一致；`--no-gateway`/`--uninstall` 清空共享 LAN 并保留 `auto_route`。
- UCI/LuCI：`/etc/config/gullix`（gateway/service 两节，包含 enabled/lan_if/shared_lan/masquerade/auto_route/prefix/data_dir/web_enabled/web_listen）；`gullix-gateway-sync` 安装为 `/usr/sbin/gullix-gateway-sync`，支持 UCI apply 与 `--from-conf` 同步 gateway.conf/UCI/gateway-settings/nft/sysctl，nft 校验与 fw4 reload；procd 核心启动前调用同步；Web 保存路由设置后调用 `--from-conf --no-restart` 并在失败/缺失时返回警告。LuCI 页面（`htdocs/luci-static/resources/view/gullix/gateway.js`）、菜单与 rpcd ACL 源文件已加入，未在真实 LuCI 上实测。
- opkg/ipk：新增 `build-ipk.sh`（ar + `debian-binary` + `control.tar.gz` + `data.tar.gz`；control 依赖、架构映射、conffiles=/etc/config/gullix、postinst/prerm 语法检查）和 `Makefile` 模板；包内包含核心/init/Web(可选)/TUI(可选) 二进制、procd 脚本、sync 助手、common/nft、默认 UCI、LuCI 文件；不自动创建身份或激活账号；prerm 停止/禁用服务并移除 nft/sysctl；卸载默认保留 `/var/lib/gullix`。
- TUI：新增第 8 页“路由/Routes”与 `:routes`、`:auto-route on/off` 命令；显示 TUN 状态/接口/虚拟 IP、auto_route、共享 LAN、每对端路由（对端/网段/网关/IP/接口/授权/安装/状态/详情/更新时间），支持切换 auto_route（保留 shared_lans）与手动刷新；旧核心返回 Unimplemented 时显示“不支持”提示。
- 文档：更新 `deploy/openwrt/README.md`、`docs/FRIEND_TRUST_DESIGN.md` 第 16 章状态表；未实现项保持明确（出口节点/全流量 WAN、DNS/DHCP、真实 OpenWrt/LuCI 硬件、真实 opkg 安装、Windows 真机、macOS）。

### 11.2 脚本 / staging / 打包 / nft 验证（BHF-b）

环境：BHF-b（Ubuntu 22.04 root，Go 1.27.0）；使用 `/opt/build/out` 静态二进制和 staging root（`--root`，不触碰真实 OpenWrt 系统/生产服务）。

| 验证项 | 结果 |
| --- | --- |
| shell 语法 | `install.sh`、`gullix-gateway-sync.sh`、`gateway-common.sh`、`build-ipk.sh`、`build-package.sh`、`client-route.sh` 的 `sh -n` 与 `busybox sh -n` 通过 |
| 多 LAN staging 安装 | `--gateway --lan-cidr 192.168.2.0/24 --lan-cidr 192.168.10.0/24` 写入 UCI 两条 `shared_lan`、`gateway-settings.json` 两个网段、nft `ip daddr { 192.168.2.0/24, 192.168.10.0/24 }` |
| UCI 校验与更新 | 重叠网段安装失败且不写配置；UCI `auto_route='0'` 更新安装后保留，并同步到 `gateway-settings.json` |
| `gullix-gateway-sync` | 安装后的 helper（含相对库/模板路径）可执行；`--from-conf` 从 gateway.conf 更新 UCI/settings/nft；`apply` 从 UCI 应用；nft `-c -f` 对 fw4 片段校验通过 |
| no-gateway / uninstall | `--no-gateway` 清空 `shared_lans` 并移除 nft/sysctl；`--uninstall` 移除服务/UCI/二进制/规则，保留数据目录 |
| ipk | `build-ipk.sh` 生成 `Gullix-Gateway-0.7.5-openwrt-amd64.ipk`；`ar t` 含 `debian-binary/control.tar.gz/data.tar.gz`；control 元数据、conffiles、postinst/prerm 语法检查通过；未做真实 opkg 安装 |
| LuCI 静态检查 | `node --check` 通过 gateway.js；menu/ACL JSON 解析通过；未在真实 LuCI 渲染/提交 |
| 自动化脚本 | 新增 `deploy/openwrt/test.sh` 跑通上述 staging/打包/语法检查（`ALL OPENWRT STAGING TESTS PASSED`） |

### 11.3 BHF-b 真实 netns 多 LAN 自动路由验证

环境：BHF-b root；独立 network namespaces `p6a`（客户端 A）、`p6b`（网关 B，`br-lan` 同时配置 192.168.2.1/24 与 192.168.10.1/24）、`p6c1`（192.168.2.10/24）、`p6c2`（192.168.10.10/24）；A/B 通过 veth 直连（10.10.0.1 ↔ 10.10.0.2）；真实 `gullix-core-linux` + `gullix-web-linux`（`--no-core-autostart`）；临时身份/数据目录；手动信任 + 显式 `tun.join`（跨账号手动 trust 场景）；B 的 nft 由 `install.sh --root <staging> --platform linux --gateway --lan-if br-lan --lan-cidr ... --lan-cidr ...` 生成并加载；`/etc/hosts` 用 private mount namespace 隔离；未连接生产灯塔/激活服务。

| 验证项 | 结果 |
| --- | --- |
| 双 LAN 自动路由 | B Web `POST /api/routes/settings` 设置两个 shared LAN；A 对每个 CIDR 授予 `lan.route` 后，无需手工路由，OS/API 自动出现两条经 B TUN IP 的路由（`192.168.2.0/24`、`192.168.10.0/24`） |
| 两个 LAN 主机可达 | A ping C1（192.168.2.10）与 C2（192.168.10.10）均 3/3 成功（脚本中按 1 包验证通过）；无 NAT 时 C 端可见 A 的 TUN 源 IP（继承 P5 验证） |
| 移除一个共享 LAN | B 改为仅 `192.168.2.0/24` 后，A 仅保留该路由并删除 `192.168.10.0/24`；C2 不可达、C1 仍可达 |
| 未配置/WAN 安全 | A 路由表无默认路由；ping 198.51.100.1 失败；B nft 末尾 `iifname "gx-*" drop` 仍生效 |
| 清理 | 测试结束停止临时核心/Web，删除 namespaces/veth/bridge；BHF-b 主机 `/etc/hosts` 未修改；临时 `/tmp/p6netns` 已删除；未触碰生产 `gullix-activation`/Nginx/灯塔 |
| 未实测 | 真实 OpenWrt 固件 procd/fw4/LuCI、真实 opkg 安装、真实 Windows↔OpenWrt 双机与 Windows 真机 Wintun/路由冒烟 |

### 11.4 Go / Flutter 回归

- BHF-b `go test -count=1 ./tui ./web` 通过；`go test -count=1 ./...` 结果见最终交付报告。
- TUI 新增 `tui/routes_test.go`（路由行/详情/空状态/不支持回退；自动路由切换的 RPC 实际调用沿用既有 action 路径，未在模拟终端中单独端到端驱动）。
- Web 新增 `web/routes_test.go`（单/多 LAN gateway.conf 更新、同步助手调用、缺失助手警告、清空同步）。
- 本轮未修改 Flutter/Windows 安装包；共享核心与 TUI/Web 变更不改变 Windows 客户端既有协议/权限语义。

## 12. OpenWrt 24.10.8 x86_64 真机固件（KVM VM）复验（2026-12-22）

环境：BHF-b（Ubuntu 22.04，KVM）；OpenWrt 24.10.8 r29233 x86_64 generic-ext4-combined 官方镜像（sha256 `23872c64...`），QEMU 6.2/KVM；未触碰生产激活服务、Nginx、灯塔、state 或 BHF 本机网络。镜像内 `opkg update` 成功；已安装 `kmod-tun`、`ip-full`、`ca-bundle`、`luci`，`/dev/net/tun` 存在。

| 验证项 | 结果 |
| --- | --- |
| 官方 opkg 安装 | 旧包为 ar 格式被 opkg 报 `Malformed package file`；改为 OpenWrt 官方 gzip tar 格式（`./debian-binary`、`./data.tar.gz`、`./control.tar.gz`）后 `opkg install` 成功，`RC=0` |
| 安装内容 | `/opt/gullix/{gullix-core,gullix-init,gullix-web,gullix-tui}`、`/etc/init.d/gullix-{core,web}`、`/etc/config/gullix`、`/usr/sbin/gullix-gateway-sync`、LuCI JS/menu/ACL 文件均存在 |
| procd | `gullix-init` 初始化身份；`/etc/init.d/gullix-core enable/start` 后 `ubus call service list` 显示 instance1 `running=true`；核心日志显示 gRPC `127.0.0.1:9000` 与 UDP 5502 就绪 |
| fw4/nft | UCI 设置 `gateway.enabled=1`、`shared_lan=192.168.2.0/24`，`gullix-gateway-sync apply` 后 `/etc/nftables.d/gullix-gateway.nft` 生成，`nft list chain inet fw4 gullix_gateway_forward` 可见全部 MSS/accept/drop 规则；`net.ipv4.ip_forward=1` |
| LuCI | root 登录后 `/cgi-bin/luci/admin/services/gullix` 返回 200，页面含 `Gullix Gateway`/`luci-app-gullix`；`/luci-static/resources/view/gullix/gateway.js` 返回 200；菜单 JSON 中 `admin/services/gullix` 可解析 |
| 持久化 | 发现 OpenWrt `/var -> tmpfs`，默认 `/var/lib/gullix` 重启丢失；改为 `/etc/gullix/data` 后，重启 VM，`/etc/gullix/data/config/core.ini` 保留、procd 核心 `running=true`、UCI `shared_lan`、`gateway-settings.json`、fw4 链与 `ip_forward=1` 全部恢复 |
| 未实测 | 真实 OpenWrt 硬件的 Wi-Fi/交换机、真实 Windows↔OpenWrt P2P/TUN 数据面、OpenWrt 25.x/apk 包管理器、真实 opkg 升级/卸载后清理；VM 为 512MB 内存、无生产数据/Key |

## 13. OpenWrt 25.12/apk、旧 UCI 迁移、fw4 include 修复与真实 Windows↔OpenWrt TUN 复验（2026-12-22）

### 13.1 OpenWrt 25.12.7 / apk（x86_64 KVM VM）

- 官方 `openwrt-25.12.7-x86-64-generic-ext4-combined.img.gz`（sha256 `968ef1e1...`），OpenWrt 25.12.7 r33553；`/dev/net/tun`、`kmod-tun`、`ip-full`、`ca-bundle`、`luci` 就绪。
- `build-apk.sh` 从同源 `.ipk` 提取 payload/control，使用 OpenWrt 25.12 SDK host `apk mkpkg` 生成 ADB v3 `.apk`；`gullix-gateway-26.3.0-r1.apk` 安装成功，procd `gullix-core` 正常运行，UCI/fw4/LuCI 文件齐全。
- 25.12 实测 `gullix-gateway-sync` 自动注册 `firewall.gullix_gateway` include，`nft list chain inet fw4 gullix_gateway_forward` 与 fw4 `forward` accept 规则存在，`ip_forward=1`；重启后 `/etc/gullix/data` 身份、UCI、fw4 规则与 procd 服务恢复。
- 25.12 上模拟旧 UCI `data_dir=/var/lib/gullix` + `/var/lib/gullix` 数据，重新安装新包后 post-install 自动复制到 `/etc/gullix/data` 并更新 UCI；24.10.8 同样通过 opkg postinst 实测迁移成功。
- 25.12 上 `apk` 升级因 120MB 测试镜像剩余空间不足失败（20MB 可用无法同时容纳旧/新 51MB 安装），已用 `apk del` 后重新安装完成迁移验证；真实设备需足够 overlay 空间。

### 13.2 fw4 forward 真实缺陷与修复

- 在真实 OpenWrt 25.12 上，仅 priority -10 的 `gullix_gateway_forward` 接受 `gx-* -> LAN` 并不足够：fw4 自己的 `forward` 链（priority filter，policy drop，末尾 `handle_reject`）仍会执行，实测从 A ping C 返回 `Destination Port Unreachable`，fw4 `forward` 链计数增加。
- 修复：新增 `gullix-gateway-fw4.sh`（UCI firewall include，type=script），在 fw4 `forward` 链顶部插入精确 `iifname "gx-*" oifname "br-lan" ip saddr 10.240.0.0/16 ip daddr { <shared_lans> } accept comment "gullix-gateway"`；`install.sh`/`gullix-gateway-sync` 自动注册/移除 `firewall.gullix_gateway` include，`prerm` 卸载清理；安装前备份 `firewall.config`，失败恢复。
- 修复后真实 Linux A↔OpenWrt B：A→C ping 成功、HTTP 返回 `P6-LAN-OK`；B→C 原始连接与 TUN 返回均验证。

### 13.3 真实 Windows↔OpenWrt B↔LAN C TUN 转发

- 环境：BHF Windows（真实 Windows 客户端/核心，临时添加测试信任后已还原），OpenWrt 25.12.7 VM（B，KVM，公网 UDP hostfwd 15502→5502），C 为 B 内独立 veth/netns LAN 主机 `192.168.2.10`（uhttpd 8080），A/B 分别获得 TUN `10.240.1.1`/`10.240.1.2`；跨账号手动信任、显式 `tun.join` 与 A 的 `lan.route` 授权。
- 实测结果：Windows BHF `ping 192.168.2.10` 2/2 成功；`curl http://192.168.2.10:8080/` 返回 `P6-LAN-OK`；Windows 自动路由 `192.168.2.0/24` 指向 B 的 TUN 接口。
- 清理：通过 gRPC `DisconnectInfoByName`、移除 `lan.route`/`tun.join` 权限和 `TrustPeer`；BHF `whitelist` 与 `peer-permissions.json` 与测试前备份 diff 为空；BHF TUN/路由已移除；B 停止并保留 VM 镜像；生产 `gullix-activation`/Nginx active；未重启生产服务。
- 注意：该测试为了使用真实 Windows TUN，临时向 BHF 生产核心加入/移除了单个测试信任条目（未改其它配置/数据，测试后完全恢复）；测试机为 KVM VM，不是真实 OpenWrt 路由器硬件。

### 13.4 V3s `.ipk` 格式

- `package-v3s.py` 改为 OpenWrt 风格 gzip 压缩 tar（`./debian-binary`、`./data.tar.gz`、`./control.tar.gz`），不再生成 Debian ar；`.github/workflows/v3s.yml` 改为 tar 解包校验。
- 生成 `gullix-v3s_26.3.0-2_v3s_armv7_glibc.ipk` 为 gzip tar；在真实 OpenWrt 24.10 opkg 上以 `--add-arch v3s_armv7_glibc:1`/`--force-depends` 验证包可解析、control 正确、postinst 执行并存装文件（x86 VM 根分区空间不足只影响 opkg status 写回，随后已清理）；真实 V3s 设备/内核仍待上板复验。
