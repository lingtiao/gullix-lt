# Gullix 自建激活/好友服务

兼容官方 `account.Client` 的设备激活服务，并扩展好友发现、分享码与信任请求（在线/离线）能力。

设计文档见 [`docs/FRIEND_TRUST_DESIGN.md`](../docs/FRIEND_TRUST_DESIGN.md)。

## 运行

```sh
node server.js
```

环境变量：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `GULLIX_ACTIVATION_PORT` | `8788` | 监听端口（仅绑定 `127.0.0.1`） |
| `GULLIX_ACTIVATION_STATE` | `./state.json` | 状态文件路径，权限 600 |
| `GULLIX_ADMIN_TOKEN` | — | 管理令牌（优先于令牌文件，便于测试/临时部署） |
| `GULLIX_ADMIN_TOKEN_FILE` | `./admin-token` | 管理令牌文件路径（生产为 `/opt/gullix-activation/admin-token`，权限 600） |
| `GULLIX_ADMIN_FAIL_LIMIT` | `20` | 单 IP 管理认证失败次数上限（窗口内） |
| `GULLIX_ADMIN_FAIL_WINDOW_MS` | `300000` | 管理认证失败限速窗口（毫秒） |
| `GULLIX_PUBLIC_RATE_LIMIT` | `300` | 公开接口每窗口请求上限（按 token 哈希 / publicKey / IP） |
| `GULLIX_PUBLIC_RATE_WINDOW_MS` | `60000` | 公开接口限速窗口（毫秒） |
| `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS` | `0`（严格模式） | 仅当显式设为 `1/true/yes/on` 时允许任意合法格式的未登记 Key 激活并自动登记；默认仅允许 `state.keys` 中已登记且未吊销的 Key |
| `GULLIX_TRUST_PROXY` | `0`（关闭） | 显式设为 `1/true/yes/on` 时，仅对来自可信代理的请求解析 `X-Real-IP` / `X-Forwarded-For` 作为客户端 IP；否则始终使用 socket 对端地址 |
| `GULLIX_TRUSTED_PROXIES` | `127.0.0.1,::1` | 可信代理 IP/CIDR 列表（逗号分隔）；设置后替换默认值。仅当 `GULLIX_TRUST_PROXY=1` 且对端在该列表中时才信任代理头 |

生产部署：`BHF-b` 的 `/opt/gullix-activation`，由 systemd `gullix-activation.service` 运行，Nginx 将 `https://active.lt12138.top` 反向代理到 `127.0.0.1:8788`。

当前生产配置（systemd drop-in `/etc/systemd/system/gullix-activation.service.d/10-p3.conf`）：

- `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=0`：严格激活模式（默认）。
- `GULLIX_TRUST_PROXY=1`、`GULLIX_TRUSTED_PROXIES=127.0.0.1,::1`：Nginx 现有站点已设置 `X-Real-IP $remote_addr` 与 `X-Forwarded-For $proxy_add_x_forwarded_for`，直接启用可信代理 IP 解析。
- 若 Nginx 前还有 CDN/反向代理（例如 Cloudflare），应由 Nginx 的 `real_ip_header`/`set_real_ip_from` 先将 `$remote_addr` 还原为真实客户端地址，否则本服务看到的是 CDN 回源地址。

## 认证

所有接口（除 `/api/device/challenge` 外）都需要设备证明：

```json
{
  "token": "设备激活时获得的 64 位 token",
  "publicKey": "设备 Ed25519 公钥（64 位 hex）",
  "challengeId": "先调用 /api/device/challenge 获得",
  "signature": "设备私钥对 challenge 字符串字节的 Ed25519 签名（hex）"
}
```

挑战一次性使用，有效期 2 分钟。新接口在业务字段之外都要带上以上 4 个字段。

## 设备激活（兼容 account.Client）

| 接口 | 请求 | 响应 |
| --- | --- | --- |
| `POST /api/device/challenge` | `{key, publicKey}` 或 `{token, publicKey}` | `{challengeId, challenge}` |
| `POST /api/device/activate` | `{key, publicKey, name, challengeId, signature}` | Status + `token` |
| `POST /api/device/validate` | `{token, publicKey, name, challengeId, signature}` | Status |
| `POST /api/device/unbind` | 设备证明 | 解除当前设备绑定：`{success: true, status: "unbound"}` |
| `POST /api/device/account-peers` | 设备证明 | 同账号设备 `{pubkey: name}` |

**严格激活模式（默认）**：仅管理员后台登记且未吊销的 Key（`state.keys` 中 `status: "active"`）可用于激活；管理员生成的新 Key 立即可用。未登记 Key 在 `/api/device/activate` 返回 403 且不会自动写入 `state.keys`；已吊销 Key 同样返回 403。挑战接口只校验 Key 格式（便于客户端按原协议发起激活），最终准入在激活接口执行。兼容开关 `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=1` 可临时恢复“任意合法 GX1 Key 激活并自动登记”的旧行为。

同一 Key 的设备属于同一账号；同 Key 设备通过 `account-peers` 自动互信。

### 设备解绑 / 切换激活 Key

`POST /api/device/unbind` 请求体为现有设备证明字段 `{token, publicKey, challengeId, signature}`（挑战一次性消费）。

成功响应：

```json
{ "success": true, "status": "unbound" }
```

行为：

- 校验设备签名；无效 token/已吊销 token 返回 401，签名或挑战无效返回 400。
- 将该 `publicKey` 对应记录（含当前 token）标记为 `status: "revoked"` 并写入 `revokedAt`（保留审计记录），旧 token 之后调用 `/api/device/challenge`、`/api/device/validate`、`account-peers`、好友/信任等接口均返回 401。
- 与该设备相关且仍为 `pending` 的信任请求标记为 `canceled`（`respondedAt` 记录时间，`cancelReason: "device_unbound"`）；已建立的好友关系、待处理好友申请、分享码与拉黑记录为账号级/保留，不随设备解绑删除。
- 解绑后 `account-peers` 与 `friend/devices` 不再返回该设备（`devicesOfAccount` 只包含非 `revoked` 设备）。
- `POST /api/device/activate` 查找已有设备绑定时忽略 `revoked` 记录：同一设备公钥解绑后可用相同或不同的已登记、未吊销激活 Key 重新激活并生成新 token；未登记 Key（严格模式）或已吊销 Key 返回 403；未解绑时直接换绑其它 Key 仍返回 409。
- 客户端 `gullix-init --dir <目录> --account unbind` 调用该接口，成功后删除本地 `config/account.json`；网络/服务端失败时保留本地凭据。

## 管理后台与安全加固

### 管理认证

- 管理页面：`GET /admin/`（单文件 `admin.html`，无外部 CDN/资源；令牌只保存在浏览器 `sessionStorage`，不写入 URL/HTML）。
- 管理 API：统一位于 `/api/admin/*`，要求 `Authorization: Bearer <admin-token>`；不使用查询参数传递令牌。
- 令牌来源：启动时读取 `GULLIX_ADMIN_TOKEN`（若设置且非空）否则读取 `GULLIX_ADMIN_TOKEN_FILE`（默认 `./admin-token`，生产为 `/opt/gullix-activation/admin-token`，属主 `gullix-activation:gullix-activation`、权限 600）。
- 令牌文件不存在或为空时：所有 `/api/admin/*` 与 `/admin/` 返回 503，原有设备激活/好友/分享/信任接口继续正常工作。
- 认证使用常量时间比较（SHA-256 + `timingSafeEqual`）；令牌不出现在页面、响应、日志或审计中。
- 管理认证失败限速：同一客户端 IP 在窗口内连续失败达到 `GULLIX_ADMIN_FAIL_LIMIT` 后返回 429；失败会写入审计（`admin.auth_failed`）。
- 公开接口基础限流：按 `token` 哈希、`publicKey` 或 IP 计数，默认每 60 秒 300 次（客户端 20/30 秒轮询远低于此值），超限返回 429；管理 API 不经过该公开限流。token/publicKey 优先逻辑不变。
- **可信代理后的客户端 IP**：默认（`GULLIX_TRUST_PROXY=0`）忽略任何代理头，始终使用 socket 对端地址。显式启用且对端 IP 属于 `GULLIX_TRUSTED_PROXIES`（默认回环 `127.0.0.1,::1`）时，优先使用 `X-Real-IP`；否则取 `X-Forwarded-For` **最后一跳**（由可信代理追加），忽略客户端伪造的前置项；非法头回退 socket 地址。非可信对端即使带伪造头也不会被采信。解析后的客户端 IP 用于管理认证失败限速、公开接口无 token/publicKey 时的 IP 回退桶以及审计 `ip` 字段。

### 管理 API

| 接口 | 方法 | 请求 | 说明 |
| --- | --- | --- | --- |
| `/api/admin/login` | POST | 仅 Bearer | 校验管理员令牌并记录 `admin.login` 审计 |
| `/api/admin/overview` | GET | 仅 Bearer | 聚合统计：活跃/吊销设备、账号数、Key 数、好友、待处理好友/信任请求、分享码、拉黑、审计条数（不返回令牌/Key） |
| `/api/admin/keys` | GET | 仅 Bearer | Key 列表：`id/hash`、`prefix`、`label`、`status`、`deviceCount`/`totalDeviceCount`、创建/吊销时间；不含明文 Key |
| `/api/admin/keys` | POST | `{label?}` | 生成新 `GX1-<64 hex>` Key，登记哈希/前缀/标签；**明文 Key 仅在本次响应 `key` 字段返回一次**；立即可激活 |
| `/api/admin/keys/revoke` | POST | `{hash}` | 吊销 Key（`status:"revoked"` + `revokedAt`）；关联活跃设备全部吊销、相关 pending 信任请求取消；之后该 Key 激活返回 403，旧 token 失效 |
| `/api/admin/devices` | GET | 仅 Bearer | 设备列表（按公钥聚合）：名称、公钥前缀/哈希、账号 ID/用户名、状态、Key 状态/前缀、最后在线、好友/信任计数；不含 token、完整 Key 或完整公钥 |
| `/api/admin/devices/revoke`（别名 `/unbind`） | POST | `{id}`（公钥 SHA-256）或 `{publicKey}` | 吊销/解绑设备：所有同公钥 token 记录标记 `revoked` + `revokedAt`，取消相关 pending 信任请求；后续认证 401，peers/好友设备不再返回 |
| `/api/admin/friends` | GET | 仅 Bearer | 好友关系（含 `friendId` 别名 `id`）与好友申请（含 `requestId` 别名 `id`）概况，不返回密钥或设备 token |
| `/api/admin/trust-requests` | GET | 仅 Bearer | 信任请求列表（`requestId`、状态、设备名称/公钥前缀、账号 ID/用户名、备注与时间）；不返回完整设备公钥 |
| `/api/admin/shares` | GET | 仅 Bearer | 分享码列表（前缀、账号、状态、过期/吊销时间、使用次数）；不返回完整分享码及其哈希 |
| `/api/admin/shares/revoke` | POST | `{shareId}` | 吊销分享码，之后 `/api/share/join` 失败 |
| `/api/admin/devices/delete` | POST | `{id}` / `{publicKeyHash}` / `{publicKey}` / `{publicKeyPrefix}` 或 `{allRevoked:true}` | 删除已撤销设备记录；单目标 active 返回 409，缺失 404，前缀歧义 409；批量删除纯 revoked 公钥组并跳过含 active 记录的混合组（`skippedActive`），始终返回 200（幂等） |
| `/api/admin/keys/delete` | POST | `{hash}` / `{id}` / `{keyHash}` 或 `{allRevoked:true}` | 删除已撤销 Key 记录；active 或仍关联 active 设备返回 409，缺失 404；允许删除仍被 revoked 设备历史引用的已撤销 Key，且不会被后续保存复活；批量始终返回 200（幂等） |
| `/api/admin/friends/delete` | POST | `{friendId}` / `{id}` | 删除好友关系；双方好友列表与设备列表立即移除；缺失 404 |
| `/api/admin/friend-requests/delete` | POST | `{requestId}` / `{id}` 或 `{allResolved:true}` | 删除已处理/已过期/拒绝的好友申请；pending 单删返回 409，批量跳过 pending 并返回 `skippedPending`；缺失 404，批量始终 200（幂等） |
| `/api/admin/trust-requests/delete` | POST | `{requestId}` / `{id}` 或 `{allFinished:true}` | 删除已结束信任请求（accepted/accepted_once/rejected/blocked/expired/canceled）；pending 单删 409，批量跳过 pending；缺失 404，批量始终 200（幂等） |
| `/api/admin/shares/delete` | POST | `{shareId}` / `{id}` 或 `{allInactive:true}` | 删除已撤销/已过期分享码；仍有效单删 409，缺失 404，批量仅删除失效并跳过有效；批量始终 200（幂等） |
| `/api/admin/audit/trim` | POST | `{keep}`（1–500 整数） | 裁剪审计至最近 `keep` 条（含本次 `audit.trim` 审计，最终不超过 keep）；默认不自动清理；非法范围 400 |
| `/api/admin/audit` | GET | `?limit=1..500` | 按时间倒序返回最近管理审计（`time/action/target/result/detail/ip`），`audit` 数组最多 500 条（持久化于 `state.audit`） |

所有删除/裁剪接口：
- 仅接受 `POST` + Bearer 管理令牌；响应包含最新 `overview` 聚合统计（`audit/trim` 同时返回 `auditEntries`）。
- 单目标删除：成功 200；目标不存在 404；当前状态不允许删除（active 设备/Key、pending 好友申请或信任请求、有效分享码）409；参数无效 400。
- 批量清理：幂等 200，返回删除数量与跳过数量（重复调用删除数为 0）。
- 删除动作全部写审计；目标仅记录前缀/公钥哈希摘要/请求或好友 ID，不写完整设备公钥、激活 Key、token 或分享码明文。
- 推荐清理顺序：先删除已撤销设备记录，再删除已撤销 Key 记录，随后清理已处理好友申请、已结束信任请求、失效分享码与测试好友关系。删除 Key 不会自动删除其历史 revoked 设备记录；删除设备也不会级联删除好友/请求记录。

管理操作审计动作：`admin.login`、`admin.auth_failed`、`key.create`、`key.revoke`、`device.revoke`、`share.revoke`，以及清理动作 `device.delete`、`key.delete`、`friend.delete`、`friend_request.delete`、`trust_request.delete`、`share.delete`、`audit.trim`。审计与响应不包含完整 token、激活 Key 明文、完整设备公钥或完整分享码，仅包含前缀/哈希摘要。

### Key 行为与兼容性

- **严格模式（默认）**：只有 `state.keys[hash].status === "active"` 的已登记 Key 才能激活设备。已有 state 中 active 的 Key 继续有效；管理员生成的新 Key 立即登记并可用；未登记 Key 在激活时返回 403（不写 `state.keys`、不创建设备）；已吊销 Key 返回 403。挑战接口保持只校验 Key 格式，以兼容既有客户端流程。
- **兼容开关**：仅当显式设置 `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=1` 时，任意格式合法（`GX1-<64 位小写十六进制>`）的 Key 可激活并自动登记哈希/前缀到 `state.keys`；用于临时兼容/紧急情况，生产默认关闭。
- 已吊销 Key（`state.keys[hash].status === "revoked"`）无法再激活（HTTP 403），其关联活跃设备已全部吊销；旧 token 的 challenge/validate/account-peers/好友/信任接口返回 401。已有连接无法由服务端强制终止，但后续认证与 peers/好友可见性立即失效。
- 手动信任/跨 Key 好友仍按原有好友/信任接口管理，不在本轮变化。

## 好友

| 接口 | 请求（另加设备证明） | 说明 |
| --- | --- | --- |
| `POST /api/friend/request` | `{targetKey}` | 输入对方激活 Key 发送好友申请；若对方已向我申请则直接成为好友 |
| `POST /api/friend/requests` | — | 返回 `incoming` / `outgoing` 列表 |
| `POST /api/friend/respond` | `{requestId, accept}` | 同意/拒绝好友申请 |
| `POST /api/friend/list` | — | 好友列表 `{friendId, accountId, username, source, createdAt}` |
| `POST /api/friend/remove` | `{friendId}` | 解除好友 |
| `POST /api/friend/devices` | `{friendId}` | 好友账号下的设备列表（名称、公钥、最后在线时间） |

好友关系只允许看到设备列表并发起信任请求，不自动授予设备信任。

## 分享码

| 接口 | 请求（另加设备证明） | 说明 |
| --- | --- | --- |
| `POST /api/share/create` | `{expiresInSeconds?, singleUse?}` | 返回 `{shareId, code, expiresAt, singleUse}`，默认 7 天有效 |
| `POST /api/share/list` | — | 列出自己账号的分享码（只显示前缀、使用次数、过期/撤销状态） |
| `POST /api/share/revoke` | `{shareId}` | 撤销分享码 |
| `POST /api/share/join` | `{code}` | 使用分享码直接建立好友关系（免对方确认） |

服务端只保存分享码的 SHA-256 哈希，明文只在创建时返回一次。

## 信任请求（在线/离线）

| 接口 | 请求（另加设备证明） | 说明 |
| --- | --- | --- |
| `POST /api/trust/request` | `{targetPublicKey, note?}` | 请求信任好友账号下的某台设备；目标必须属于好友账号 |
| `POST /api/trust/pending` | — | 拉取发给本设备的待处理请求（离线时保留，默认 7 天过期） |
| `POST /api/trust/respond` | `{requestId, decision}` | `accept` / `accept_once` / `reject` / `decline_5m` / `block` |
| `POST /api/trust/outgoing` | — | 查询本设备发出的请求状态 |
| `POST /api/trust/cancel` | `{requestId}` | 取消未处理的请求 |

状态机：`pending` → `accepted` / `accepted_once` / `rejected` / `blocked` / `expired` / `canceled`。
响应中的 `accepted` 只表示对方已同意；设备白名单写入由客户端调用本机核心 `TrustPeer` 完成。

## 测试

```sh
node test.js
```

测试覆盖：同账号设备列表、非法签名、好友申请与确认、好友设备列表、一次性分享码、在线/离线信任请求、非好友请求拒绝、拉黑、解除好友、设备解绑/旧 token 失效/待处理信任请求取消/解绑后用相同或新 Key 重新激活；严格激活模式（既有 active Key、管理员新建 Key、未登记/已吊销 403 且不污染 state、解绑后重新激活、兼容开关）；可信代理 IP 解析与限流（未启用忽略伪造头、启用后 X-Real-IP/XFF 最后一跳分客户端限速、前置伪造无效、X-Real-IP 优先、token/publicKey 优先、非可信代理忽略头）；管理后台认证/页面、Key 生成/吊销/删除、设备吊销/删除、好友/申请/信任请求/分享码删除规则与幂等、审计裁剪、旧版 state.json 自动迁移与幂等重启、管理令牌文件缺失时 503 且公开接口正常。

## 状态文件（schemaVersion 2）

```json
{
  "schemaVersion": 2,
  "devices": { "<token>": { "publicKey": "...", "name": "...", "username": "...", "activatedAt": "...", "accountKey": "<sha256(key) 64 hex>", "lastSeenAt": "...", "status": "active | revoked", "revokedAt": "..." } },
  "keys": { "<sha256(key)>": { "hash": "...", "prefix": "GX1-xxxxxxxx", "label": "", "status": "active | revoked", "createdAt": "...", "revokedAt": null, "legacy": true? } },
  "audit": [ { "time": "...", "action": "key.create", "target": "GX1-xxxxxxxx (#hash12)", "result": "success", "detail": "", "ip": "..." } ],
  "friendRequests": [],
  "friendships": [],
  "shareCodes": {},
  "trustRequests": [],
  "blocks": []
}
```

- `accountKey`、好友关系的 `accountA/accountB`、分享码 `accountKey`、信任请求 `fromAccountKey/toAccountKey` 均保存激活 Key 的 SHA-256 哈希，不保存明文 Key；好友申请中的 `fromAccountId/toAccountId` 继续使用 `sha256(key).slice(0,24)` 账号 ID，与旧版本完全兼容。
- `keys` 记录 Key 的哈希、前缀、标签、状态与时间（旧 Key 迁移后标记 `legacy: true`）；`audit` 最多保留 500 条。
- **自动迁移**：启动时如检测到旧版状态（无 `schemaVersion:2`，或仍存在明文 `GX1-...` 的 accountKey），先将原 `state.json` 复制为同目录 `state.json.bak-migrate-v2-<ISO 时间戳>`（权限 600），再原子写入迁移后的状态；重复启动幂等，不会重复备份或改动数据。旧设备 token、好友、好友申请、分享码、信任请求继续可用（含真实旧版 state 兼容测试）。
- 说明：迁移备份与旧备份文件仍可能包含迁移前的明文激活 Key，请保持 `state.json*` 权限 600 并妥善保管/轮换。

包含设备 token 与账号绑定关系，权限 600，请定期备份并避免公开。
