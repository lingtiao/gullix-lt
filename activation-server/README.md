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

生产部署：`BHF-b` 的 `/opt/gullix-activation`，由 systemd `gullix-activation.service` 运行，Nginx 将 `https://active.lt12138.top` 反向代理到 `127.0.0.1:8788`。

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

任何形如 `GX1-<64位十六进制>` 的 Key 都可用于激活，同一 Key 的设备属于同一账号；同 Key 设备通过 `account-peers` 自动互信。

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
- `POST /api/device/activate` 查找已有设备绑定时忽略 `revoked` 记录：同一设备公钥解绑后可用相同或不同的激活 Key 重新激活并生成新 token；未解绑时直接换绑其它 Key 仍返回 409。
- 客户端 `gullix-init --dir <目录> --account unbind` 调用该接口，成功后删除本地 `config/account.json`；网络/服务端失败时保留本地凭据。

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

测试覆盖：同账号设备列表、非法签名、好友申请与确认、好友设备列表、一次性分享码、在线/离线信任请求、非好友请求拒绝、拉黑、解除好友、设备解绑/旧 token 失效/待处理信任请求取消/解绑后用相同或新 Key 重新激活。

## 状态文件

```json
{
  "devices": { "<token>": { "publicKey": "...", "name": "...", "accountKey": "...", "lastSeenAt": "...", "status": "active | revoked", "revokedAt": "..." } },
  "friendRequests": [],
  "friendships": [],
  "shareCodes": {},
  "trustRequests": [],
  "blocks": []
}
```

包含设备 token 与账号绑定关系，权限 600，请定期备份并避免公开。
