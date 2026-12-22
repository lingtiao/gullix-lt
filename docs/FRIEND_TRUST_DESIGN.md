# Gullix 自建好友发现与信任设计文档

版本：草案 v1.1  
状态：待实现  
适用仓库：`lingtiao/gullix-lt`（fork，后续以本仓库为主）  
最后更新：2026-12-18

---

## 1. 背景与目标

### 1.1 背景

当前自建部署由三部分组成：

- **灯塔**：阿里云 `8.134.201.77:5504`，自用 private 模式，负责设备发现、打洞协调和中继。
- **激活服务**：`BHF-b` 的 `/opt/gullix-activation`，公网 HTTPS `https://active.lt12138.top`，兼容官方 `account.Client` 协议。
- **客户端**：Gullix 26.3（Windows / Linux / macOS / Android）。

现有行为：

- 同一激活 Key 的设备通过 `/api/device/account-peers` 返回设备列表，客户端自动加入白名单（“同账号 · 自动白名单”）。
- 不同 Key / 不同账号 / 官方账号设备之间，只能手动复制并粘贴 64 位设备公钥进行“添加信任节点”。
- 核心已有未授权设备接入审批：对方发起连接时，客户端弹出“新的连接请求”，可“接受并信任”；但前提是发起方已经知道对方设备公钥。

### 1.2 目标

为 4–5 台个人设备及少量朋友提供**低摩擦但可控**的接入体验：

1. 一个自建激活服务支持多把 Key，每把 Key 对应一个独立账号组。
2. 通过“添加对方 Key / 分享码 / 分享链接”发现对方账号下的设备列表。
3. 在界面中点击“请求信任”，对方在界面直接同意，双方无需手动复制公钥即可建立信任和连接。
4. 朋友设备默认最小权限，服务访问和 TUN 需按设备显式授权。
5. 支持离线信任请求，双方无需同时在线。
6. 保持同 Key 自有设备自动互信的便利性。

### 1.3 非目标

- 不实现完整即时通讯、群组或社交动态。
- 不把激活服务变成权限执行点：最终信任和权限始终由各设备本机核心决定。
- 不改变官方账号服务；本设计只扩展自建激活服务与客户端。
- 不做真正的高可用集群（单机 + 备份即可）。

---

## 2. 已确认的产品决策

| 决策项 | 结论 | 说明 |
| --- | --- | --- |
| 同 Key 自动互信 | **保留** | 同 Key 视为“自己的设备组”，继续自动白名单；朋友使用独立 Key |
| 添加对方 Key | **需要对方确认好友申请** | 输入 Key 后仅发送好友申请，对方同意后才互相可见设备列表 |
| 分享码/分享链接 | **可免确认建立好友关系** | 分享码由账号拥有者主动创建，使用即代表授权；支持有效期、一次性、撤销 |
| 好友设备默认权限（服务/TUN） | **先拒绝，再按设备授权** | 跨 Key 好友设备连接后默认不能访问已发布服务、不能参与 TUN |
| 同 Key 自有设备默认权限 | **保持现状：默认允许** | 保持现有体验 |
| 离线信任请求 | **支持** | 激活服务暂存待审批请求，对方上线后处理 |
| 信任与好友关系边界 | **严格分离** | 好友关系只授予“设备可见 + 可发起信任请求”，不自动授予节点信任或服务/TUN 权限 |

---

## 3. 核心概念

| 概念 | 说明 |
| --- | --- |
| 账号（Account） | 由一把自建激活 Key 定义的设备组；每台设备激活后归属一个账号 |
| 设备（Device） | 由 Ed25519 公钥唯一标识；名称、token、状态属于设备 |
| 好友关系（Friend） | 两个账号之间的双向可见关系，允许双方看到对方设备列表并发送信任请求 |
| 好友申请（Friend Request） | 通过输入对方 Key 发起的有状态请求，需对方确认 |
| 分享码（Share Code） | 账号拥有者创建的短期/一次性凭据，使用后直接建立好友关系 |
| 设备信任（Device Trust） | 本机白名单中的设备公钥；决定能否建立节点连接 |
| 信任请求（Trust Request） | 设备级请求：A 请求信任 B 的某台设备，B 同意后写入白名单 |
| 能力授权（Grant） | 已信任设备对服务访问 / TUN 组网的权限；跨 Key 默认拒绝 |

---

## 4. 总体架构

```
┌──────────────┐        HTTPS         ┌────────────────────────┐
│ Gullix 客户端 │ ───────────────────▶ │ 自建激活/好友服务       │
│ (Flutter)     │  账号激活/好友/信任   │ active.lt12138.top      │
└──────┬───────┘                      │ SQLite + HTTP API       │
       │ TLS gRPC (127.0.0.1)         └──────────┬─────────────┘
       ▼                                        │ 仅提供发现与待审批队列
┌──────────────┐   QUIC/UDP 5504    ┌───────────▼───────┐
│ 本机 Go 核心  │ ◀────────────────▶ │ 自建灯塔（阿里云） │
│ 白名单/权限   │   发现/直连/中继     └───────────────────┘
└──────────────┘
```

职责划分：

- **激活/好友服务**：设备激活、账号校验、好友关系、分享码、设备目录、信任请求的离线队列与状态同步。
- **客户端**：界面展示好友设备、发起/处理请求、调用核心 `TrustPeer` / `Connect`、管理权限。
- **核心**：设备身份验证、白名单信任判定、连接建立、服务转发与 TUN，以及逐设备权限执行。
- **灯塔**：按公钥发现与转发协调，不参与好友或权限判定。

---

## 5. 信任模型

### 5.1 三层分离

1. **好友可见性**：好友关系允许双方列出对方账号下的设备（名称、公钥、最后在线时间）。
2. **设备信任**：设备是否在本机白名单中。好友关系不自动产生信任；跨 Key 设备必须通过信任请求或已有连接审批显式同意。
3. **能力权限**：信任设备可访问哪些服务、是否可参与 TUN。跨 Key 好友默认拒绝服务与 TUN，按设备授权；同 Key 自有设备保持默认允许。

### 5.2 信任判定规则

- 拉黑（Block）优先级最高：被拉黑设备无法建立连接、看不到好友设备、待处理请求作废。
- 同 Key 账号：沿用 `/api/device/account-peers` 自动白名单；自家设备保持默认服务/TUN 允许。
- 跨 Key 好友：
  - 未经信任请求同意前，不能建立连接；
  - 同意后双方写入本地白名单；
  - 默认 `tun.join` 拒绝、服务访问拒绝；
  - 通过设备权限页显式授权后生效。
- 信任请求的最终结果由目标设备本地核心写入白名单，激活服务只做请求暂存/状态同步，不直接修改设备白名单。

---

## 6. 功能需求

### 6.1 多 Key 账号

- `FR-1` 同一激活服务支持管理员登记的 `GX1-<64 hex>` Key；每把 Key 对应独立账号。默认严格激活模式：仅 `state.keys` 中已登记且未吊销的 Key 可激活，未登记或已吊销 Key 在激活接口返回 403 且不会自动登记。仅当显式设置 `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=1` 时，才允许任意合法格式 Key 激活并自动登记（兼容/紧急开关，生产默认关闭）。
- `FR-2` 不同账号设备列表互不可见，除非建立好友关系。
- `FR-3` 同 Key 设备仍自动加入白名单。

### 6.2 好友关系

- `FR-4` 用户输入对方**激活 Key** 发起好友申请；对方同意前双方看不到彼此设备列表。
- `FR-5` 对方在界面看到好友申请（申请人账号标识、申请人设备名、时间），可同意/拒绝/拉黑。
- `FR-6` 好友关系双向；同意后双方均可查看对方设备列表。
- `FR-7` 账号拥有者可创建分享码/分享链接：支持有效期（默认 7 天）、一次性使用、可撤销；使用时直接建立好友关系。
- `FR-8` 解除好友后，双方不再看到对方设备列表，也不能发起新的信任请求；已有节点连接保持到手动断开（后续可加“撤销即断开”）。

### 6.3 设备列表

- `FR-9` 好友设备列表返回：设备名称、设备公钥、最后在线时间（可选备注）；不返回 token、PassKey、激活 Key。
- `FR-10` 客户端将好友设备显示在“好友设备”区域，每台设备有“请求信任”按钮，并显示请求状态（可请求/等待对方同意/已信任/被拒绝）。

### 6.4 信任请求（在线 + 离线）

- `FR-11` A 点击“请求信任”：客户端先在本机 `TrustPeer` 写入 B 的设备公钥（本地同意），同时向激活服务提交信任请求。
- `FR-12` 若 B 在线，B 客户端立即弹出“新的信任请求”，展示 A 的设备名称、公钥、来源账号/好友备注和时间；选项：
  - 接受并信任：B 写本机白名单，后续允许连接；
  - 接受一次：仅本次连接允许（复用核心审批能力，不持久化白名单）；
  - 拒绝；
  - 拒绝 5 分钟；
  - 拉黑。
- `FR-13` B 接受后，A 客户端收到结果，调用核心 `Connect(B 设备公钥)`，经灯塔发现并建立连接。
- `FR-14` 支持离线：B 离线时请求保存在激活服务，B 下次启动/轮询时看到待处理列表；过期时间默认 7 天。
- `FR-15` 请求状态：`pending` / `accepted` / `rejected` / `expired` / `canceled` / `blocked`。
- `FR-16` 同一对设备只保留一条 `pending` 请求；发起方可取消；被拒绝/过期后可重新发起（有频率限制）。
- `FR-17` 拉黑黑名单优先：拉黑后自动取消双向待处理请求，并拒绝后续好友申请/信任请求。

### 6.5 权限

- `FR-18` 同 Key 自有设备：默认允许访问已发布服务、默认允许参与 TUN（保持现状）。
- `FR-19` 同 Key 自有设备默认允许；跨 Key 好友/手动信任设备默认拒绝服务访问与 TUN；在设备详情“权限”中逐项开启：
  - TUN 组网：`tun.join` 开关。
  - 服务访问：支持“全部允许”与按目标地址/网段、协议（TCP/UDP）、端口范围授权（沿用 proto 中 `PeerPermissionGrant` 字段语义）。
  - **服务访问语义（D2 实现）**：
    - 全部允许：`forward.access` 全空字段表示访问全部已发布服务；同账号设备默认处于此状态，手动关闭后进入默认拒绝。
    - 默认拒绝：手动信任/跨账号好友默认拒绝；同账号关闭“允许访问全部已发布服务”后也默认拒绝。
    - 细规则：默认拒绝时，`ForwardGrants` 中任意一条匹配目标即允许（多条规则取并集/OR）；规则匹配 `Forward.Info.LAddr` 的 IP 与 `Forward.Info.Proto`（tcp/udp）。
    - 字段：`Network` 为目标 IP 或 CIDR，空=任意地址；`Protocol` 为 tcp/udp，空=任意协议；`PortStart`/`PortEnd` 为 1–65535，`0/0`=任意端口，单端口规范化为 `PortStart=PortEnd`；每设备最多 64 条规则。
    - 服务访问判定同时应用于消费端（`allowsForwardListen`）与发布端（`checkPublishedForward`/`allowsForwardDial`），两侧使用同一逐设备目标匹配逻辑。
- `FR-20` 全局转发目标黑名单仍是最高优先级的硬限制；逐设备规则与“全部允许”都不能绕过；目标地址解析失败按拒绝处理并记录日志。
- `FR-21` 权限变更立即生效：转发权限变化后调用 `EnforcePeerPermissions(key)`，停止该设备不再匹配现有规则的转发，不影响其他设备。

### 6.6 界面

- `FR-22` 设置页新增“账号服务地址”，可视化设置 `GULLIX_PORTAL_URL`，替代仅靠环境变量（环境变量继续兼容）。
- `FR-23` 新增“好友”入口：添加好友（输入 Key 或分享码）、好友申请、分享码管理、好友设备列表。
- `FR-24` 信任请求同时出现在弹窗与“待处理”列表；离线请求上线后提醒。
- `FR-25` 设备权限页展示来源（同账号/好友/手动信任）及当前授权状态。

---

## 7. 激活/好友服务接口设计

所有接口沿用现有设备认证方式：客户端持有 `account.json` 中的 `token`，先调用挑战接口，再用设备 Ed25519 私钥签名。除公开的挑战接口外，均需携带 `token`、`publicKey`、`challengeId`、`signature`。

### 7.1 现有接口（保留）

| 接口 | 说明 |
| --- | --- |
| `POST /api/device/challenge` | 获取挑战（激活 Key 或设备 token） |
| `POST /api/device/activate` | 激活设备并返回 token |
| `POST /api/device/validate` | 校验设备状态 |
| `POST /api/device/unbind` | 解除当前设备与激活 Key 的绑定（设备记录标记 `revoked` + `revokedAt`，旧 token 失效；见 7.5） |
| `POST /api/device/account-peers` | 同账号设备列表（同 Key 自动白名单来源） |

> 设备解绑/切换 Key：`/api/device/unbind` 使用与其他设备接口相同的四字段设备证明。成功后该设备所有有效 token 标记 `status: "revoked"` 并记录 `revokedAt`（审计保留），相关 `pending` 信任请求标记 `canceled`；`account-peers` 与 `friend/devices` 不再返回该设备，旧 token 的 challenge/validate/好友/信任请求后续均返回 401。`/api/device/activate` 在查找已有设备绑定时忽略 `revoked` 记录，因此同一设备公钥可用相同或新的**已登记且未吊销**激活 Key 重新激活（严格模式下未登记/已吊销 Key 返回 403）；未解绑时直接换绑其它 Key 仍返回 409。账号级好友关系、待处理好友申请、分享码与拉黑记录保留。客户端通过 `gullix-init --account unbind` 调用，成功后删除本地 `config/account.json`，失败不删除本地凭据。

### 7.2 好友接口（新增）

| 接口 | 请求 | 说明 |
| --- | --- | --- |
| `POST /api/friend/request` | `{targetKey}` + 设备证明 | 输入对方激活 Key 发起好友申请；若对方不存在 Key 返回 404 |
| `POST /api/friend/requests` | 设备证明 | 获取收到与发出的好友申请列表 |
| `POST /api/friend/respond` | `{requestId, accept}` + 设备证明 | 同意/拒绝好友申请 |
| `POST /api/friend/list` | 设备证明 | 获取好友账号列表及状态 |
| `POST /api/friend/remove` | `{friendAccountId}` + 设备证明 | 解除好友关系 |
| `POST /api/friend/devices` | `{friendAccountId}` + 设备证明 | 返回好友账号下设备列表（名称、公钥、最后在线） |

### 7.3 分享码接口（新增）

| 接口 | 请求 | 说明 |
| --- | --- | --- |
| `POST /api/share/create` | `{expiresIn?, singleUse?}` + 设备证明 | 创建分享码/分享链接 |
| `POST /api/share/list` | 设备证明 | 列出自己账号的分享码（脱敏/仅显示前缀和状态） |
| `POST /api/share/revoke` | `{shareId}` + 设备证明 | 撤销分享码 |
| `POST /api/share/join` | `{code}` + 设备证明 | 使用分享码，直接建立好友关系（免确认） |

### 7.4 信任请求接口（新增）

| 接口 | 请求 | 说明 |
| --- | --- | --- |
| `POST /api/trust/request` | `{targetPublicKey, note?}` + 设备证明 | 创建信任请求（目标必须是自己的好友设备，或同好友账号设备） |
| `POST /api/trust/pending` | 设备证明 | 拉取发给当前设备的待处理请求（在线/离线通用） |
| `POST /api/trust/respond` | `{requestId, decision, write?}` + 设备证明 | 接受并信任/接受一次/拒绝/拒绝 5 分钟/拉黑 |
| `POST /api/trust/outgoing` | 设备证明 | 查询自己发出的请求状态 |
| `POST /api/trust/cancel` | `{requestId}` + 设备证明 | 取消未处理请求 |

> 说明：设备白名单写入由客户端调用本机核心 `TrustPeer` 完成；`decision=accept` 时服务端同时记录结果供发起方轮询。

### 7.5 认证与安全

- 所有请求必须通过设备签名挑战校验；不信任前端传入的 `publicKey` 未经签名验证。
- 激活 Key 不在接口响应中返回；服务端只保存 Key 的哈希或等价索引。严格模式下仅已登记且未吊销的 Key 可激活，未登记/已吊销返回 403 且不自动登记；兼容开关 `GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS=1` 才恢复自动登记。
- 分享码使用至少 128 位随机数，只保存哈希，默认 7 天过期，可设一次性。
- 限流：公开接口按 token 哈希 / publicKey / 客户端 IP，管理认证失败按客户端 IP（好友申请、分享码、信任请求沿用现有公开限流与业务校验）。默认不信任任何代理头（使用 socket 对端地址）；仅当 `GULLIX_TRUST_PROXY=1` 且对端 IP 属于 `GULLIX_TRUSTED_PROXIES`（默认回环 `127.0.0.1,::1`）时，优先使用 `X-Real-IP`，否则取 `X-Forwarded-For` 最后一跳，忽略客户端伪造的前置项；非可信对端或非法头回退 socket 地址。
- 拉黑与撤销立即生效，相关待处理请求批量置为 `canceled`。

### 7.6 管理端清理接口

在既有 Bearer 管理认证与审计体系下，新增以下清理/删除接口（均返回最新 `overview` 统计）：

- `GET /api/admin/trust-requests`：返回信任请求 ID、状态、设备名称/公钥前缀、账号 ID/用户名、备注与时间；不下发完整公钥。
- `POST /api/admin/devices/delete`：按 `id/publicKeyHash/publicKey/publicKeyPrefix` 或 `{allRevoked:true}` 删除已撤销设备记录；目标公钥仍有 active 记录时单删 409，批量跳过含 active 记录的混合组并返回 `skippedActive`。
- `POST /api/admin/keys/delete`：按 `hash/id/keyHash` 或 `{allRevoked:true}` 删除已撤销 Key 记录；Key 仍为 active 或仍关联 active 设备时拒绝 409；已删除的已撤销 Key 不会被后续保存复活。
- `POST /api/admin/friends/delete`：按 `friendId` 删除好友关系，立即从双方好友列表与设备可见列表移除。
- `POST /api/admin/friend-requests/delete`：按 `requestId` 或 `{allResolved:true}` 删除已处理/已过期/拒绝的好友申请；pending 单删 409，批量跳过 pending。
- `POST /api/admin/trust-requests/delete`：按 `requestId` 或 `{allFinished:true}` 删除已结束（accepted/accepted_once/rejected/blocked/expired/canceled）记录；pending 单删 409，批量跳过 pending。
- `POST /api/admin/shares/delete`：按 `shareId` 或 `{allInactive:true}` 删除已撤销/已过期分享码；仍有效单删 409，批量保留有效记录。
- `POST /api/admin/audit/trim`：`{keep: 1..500}` 裁剪审计至最近 N 条（含本次 `audit.trim`）；默认不自动清理。

删除规则：单目标成功 200、不存在 404、active/pending/有效记录 409、参数无效 400；批量清理幂等 200（重复调用删除 0）。删除动作写入审计，目标仅用前缀/哈希摘要/ID，不写完整设备公钥、激活 Key、token 或分享码。删除 Key 不会级联删除历史 revoked 设备记录，删除设备也不会级联删除好友或请求记录。

---

## 8. 数据模型（建议 SQLite）

```sql
CREATE TABLE accounts (
  id INTEGER PRIMARY KEY,
  key_hash TEXT UNIQUE NOT NULL,   -- 激活 Key 的哈希，不存明文
  username TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE devices (
  id INTEGER PRIMARY KEY,
  account_id INTEGER NOT NULL REFERENCES accounts(id),
  public_key TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  token_hash TEXT UNIQUE NOT NULL, -- 设备凭据哈希
  activated_at TEXT NOT NULL,
  last_seen_at TEXT,
  status TEXT NOT NULL DEFAULT 'active' -- active | revoked
);

CREATE TABLE friend_requests (
  id TEXT PRIMARY KEY,
  from_account_id INTEGER NOT NULL,
  to_account_id INTEGER NOT NULL,
  from_device_key TEXT NOT NULL,
  status TEXT NOT NULL,             -- pending | accepted | rejected | expired | blocked
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL
);

CREATE TABLE friendships (
  id INTEGER PRIMARY KEY,
  account_a INTEGER NOT NULL,
  account_b INTEGER NOT NULL,
  created_at TEXT NOT NULL,
  source TEXT NOT NULL,             -- key_request | share_code
  UNIQUE(account_a, account_b)
);

CREATE TABLE share_codes (
  id TEXT PRIMARY KEY,
  account_id INTEGER NOT NULL,
  code_hash TEXT UNIQUE NOT NULL,
  expires_at TEXT NOT NULL,
  single_use INTEGER NOT NULL DEFAULT 0,
  used_count INTEGER NOT NULL DEFAULT 0,
  revoked_at TEXT
);

CREATE TABLE trust_requests (
  id TEXT PRIMARY KEY,
  from_device_key TEXT NOT NULL,
  to_device_key TEXT NOT NULL,
  note TEXT,
  status TEXT NOT NULL,             -- pending | accepted | accepted_once | rejected | blocked | expired | canceled
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  responded_at TEXT
);

CREATE TABLE blocks (
  blocker_device_key TEXT NOT NULL,
  blocked_device_key TEXT NOT NULL,
  until TEXT,                       -- NULL = 永久
  created_at TEXT NOT NULL,
  PRIMARY KEY(blocker_device_key, blocked_device_key)
);
```

MVP 可继续使用 JSON 文件 + 原子重命名，但建议直接使用 SQLite（Node 22 内置 `node:sqlite` 或 `better-sqlite3`），便于查询与备份。

---

## 9. 客户端流程

### 9.1 添加好友（输入 Key）

1. A 在“好友 → 添加好友”输入 B 的激活 Key；
2. A 客户端调用 `/api/friend/request`；
3. B 客户端轮询（复用设备校验周期）或实时收到好友申请；
4. B 在界面看到申请，点击同意；
5. 双方好友列表出现对方账号，可拉取对方设备列表；
6. 任一方点击对方某台设备的“请求信任”。

### 9.2 分享码

1. B 在“好友 → 分享码”创建（可选有效期/一次性）；
2. A 输入分享码/打开分享链接；
3. `/api/share/join` 直接建立好友关系，双方可见设备列表。

### 9.3 信任请求

1. A 点击 B 某设备的“请求信任”；
2. A 本机调用 `TrustPeer(B 公钥)`（本地先写入）；
3. A 调用 `/api/trust/request`，状态 `pending`；
4. B 在线：客户端弹窗展示 A 的设备名、公钥、好友来源；
   B 离线：请求留在服务端，上线刷新后展示；
5. B 点击“接受并信任”：
   - 本机核心 `TrustPeer(A 公钥)`；
   - 调用 `/api/trust/respond` 写回 accepted；
6. A 轮询到 accepted，调用核心 `Connect(B 公钥)`；B 的白名单已包含 A，连接直接通过；
7. A 设备列表显示已连接，后续自动互联。

### 9.4 接受一次 / 拒绝 / 拉黑

- “接受一次”不写白名单，只复用现有核心 `ConnEvent` 审批（一次性）；
- “拒绝”返回 rejected，A 可稍后重试（受频率限制）；
- “拒绝 5 分钟”写临时黑名单（复用核心 `SetPeerBlock temporary=true`）；
- “拉黑”写永久黑名单并取消双方待处理请求。

### 9.5 权限管理

- 设备详情 → 权限（D2 已实现）：
  - TUN 组网开关（`tun.join`）。
  - 服务访问总开关“允许访问全部已发布服务”（`forward.access` 空条件）；关闭时保留已有细规则并进入默认拒绝。
  - 总开关关闭时展示并按设备管理细规则：每条显示目标地址/CIDR 或“任意地址”、协议 TCP/UDP/任意、端口范围或“任意端口”、删除按钮；提供“添加规则”表单（目标地址/CIDR、协议、起止端口，仅填一个端口按单端口处理）。
  - 客户端输入校验与核心一致；核心返回错误时显示错误且不伪造成功；修改后重新拉取权限列表刷新开关/规则。
  - 默认状态：同 Key 自有设备 = 全部允许；跨 Key 好友/手动信任设备 = 全部拒绝；多条规则取并集，全局转发目标黑名单始终优先。
  - 演示模式 `DemoGateway` 同步支持 `forward.access` 全量开关与规则列表。

---

## 10. 核心改动点

1. **发起方本地信任**：客户端在“请求信任”时先调用 `TrustPeer`；同时核心 `verifyRemoteIdentity` 中的 `locallyRequested` 参数目前未实际使用，建议修正为本地主动发起的连接放行（仍需对方验证），避免发起方被本机审批阻塞。
2. **逐设备服务访问权限（D2 已实现）**：`permissions.go` / `forward_permissions.go` 实现 `ForwardGrants`（地址/网段、协议、端口范围）、全量允许与默认拒绝策略，`peer-permissions.json` 持久化兼容旧字段；发布端与消费端使用同一匹配判定，`forward-blocked-addresses` 始终优先。
3. **权限即时生效（转发部分已实现）**：修改转发权限后 `SetPeerPermission` 调用 `EnforcePeerPermissions(key)`，检查并停止不符合新规则的现有转发（只影响目标设备）；TUN 权限逻辑保持不变。
4. **审批事件增强**：`ConnEvent.meta` 可补充好友来源/备注/请求类型，客户端弹窗据此区分“新的好友申请/信任请求/普通连接请求”。
5. **核心无需感知激活 Key**：好友、分享码、离线请求均在激活服务与客户端完成；核心只处理白名单、连接与权限。

---

## 11. 安全与隐私

- 激活 Key 仅作为账号组凭据；服务端存哈希；不通过接口回显。
- 好友/分享只暴露设备名称、公钥、最后在线时间；不暴露 token、PassKey、设备地址、订阅服务内容。
- 好友申请/信任请求需要目标明确确认；拒绝不泄漏更多信息。
- 限流、审计：记录关键操作（好友申请、同意、信任、拉黑、撤销、管理端清理/裁剪）日志，保留时间可配置；管理端清理只能删除已撤销/已结束/失效记录，默认不自动清空活动数据或审计（审计裁剪需显式调用 API，保留最近 1–500 条）。
- 设备解绑/吊销（`/api/device/unbind`）后：该设备 token 记录标记 `revoked` + `revokedAt`，旧 token 的 challenge/validate/好友/信任接口后续均返回 401；待处理信任请求标记 `canceled`；`account-peers` 与好友设备可见列表移除该设备；同一设备公钥可用相同或新激活 Key 重新激活。账号级好友关系/分享码/黑名单保留；已有连接需手动断开（后续可加撤销即断开）。
- 服务端故障不影响已建立的节点连接与白名单；仅影响好友发现、激活校验和待处理请求同步。

---

## 12. 验收标准

| 编号 | 场景 | 预期 |
| --- | --- | --- |
| AC-1 | 同 Key 两台设备激活 | 自动互信，连接正常，服务/TUN 默认允许 |
| AC-2 | A 输入 B 的 Key 发起好友申请 | B 未同意前双方看不到对方设备列表；B 同意后双方可见 |
| AC-3 | A 用 B 的分享码加入 | 直接建立好友关系，无需 B 确认；过期/一次性/撤销规则生效 |
| AC-4 | 跨 Key 好友 A 请求信任 B 的设备 | B 界面收到请求；B 点击“接受并信任”后 A 自动连接成功，双方无需复制公钥 |
| AC-5 | B 离线时 A 发起信任请求 | 请求保存；B 上线后看到并处理；A 收到结果后可连接 |
| AC-6 | 跨 Key 好友连接后默认权限 | 不能访问 B 发布的服务、不能参与 TUN；授权指定服务/TUN 后可访问 |
| AC-7 | 拉黑 | 立即断开/拒绝连接，双向取消待处理请求，后续好友/信任请求失败 |
| AC-8 | 拒绝信任 | 状态为 rejected，A 不能连接；重试受频率限制 |
| AC-9 | 客户端设置激活服务地址 | 界面可配置并持久化，不依赖环境变量 |
| AC-10 | 服务端重启 | 账号、好友、分享码、待处理请求持久化不丢失 |

---

## 13. 实施阶段

### Phase 1：在线好友与信任（MVP）
- 激活服务多 Key 账号 + 好友申请/确认 + 分享码 + 好友设备列表；
- 客户端好友入口、设备列表、请求信任按钮；
- 在线信任请求弹窗 + 接受/拒绝/拉黑；
- 客户端发起信任时本机 `TrustPeer`。

### Phase 2：离线请求 + 权限
- 离线信任请求队列、过期、客户端轮询；
- 跨 Key 好友默认拒绝服务/TUN，逐设备授权页面；
- 核心逐设备转发权限实现与即时生效。

### Phase 3：管理与体验
- 激活服务管理后台（Key 生成/吊销、设备列表、好友/分享、审计、限流）——基础版已实现：`/admin/` 页面 + `/api/admin/*` Bearer 管理 API、Key/设备/分享码撤销、审计与限流、state v2 哈希迁移；详见 `activation-server/README.md`；
- 客户端设置激活服务地址 UI；
- TUN 状态/IP 展示、安装脚本、文档统一。

---

## 14. 待定项

- 好友设备列表是否显示“最后在线时间”，还是仅显示在线/离线。
- 跨 Key 好友服务授权的默认粒度（按服务条目授权 vs 按地址+端口范围授权）。
- 分享链接是否需要落地页（浏览器打开显示“在客户端中打开”）。
- 解绑/移除好友时是否立即断开已有连接。

---

## 15. 参考代码位置

- 激活客户端协议：`gullix-source/Gullix-core-main/account/client.go`
- 客户端激活流程：`gullix-windows/lib/core/gateway_native.dart`
- 核心身份验证与审批：`gullix-source/Gullix-core-main/jetty_nat/Auth.go`
- 核心权限：`gullix-source/Gullix-core-main/jetty_nat/permissions.go`、`forward_access.go`、`forward_permissions.go`；权限 RPC：`engine/desktop_rpc.go`
- 客户端权限界面：`gullix-windows/lib/ui/peer_permissions.dart`、`lib/core/peer_permission_rules.dart`、`lib/core/gateway_demo.dart`
- 客户端连接审批弹窗：`gullix-windows/lib/ui/connection_approval.dart`
- 激活服务本地副本：`activation-server/server.js`
- 现有安装说明：`docs/SELF_HOSTED_INSTALL.md`

---

## 16. 局域网网关与软路由部署设计

### 16.1 目标与边界

目标：局域网内不安装 Gullix 客户端的设备（手机、电视、打印机、NAS 等），也能通过运行 Gullix 的网关（OpenWrt 软路由或常驻 Linux 设备）访问其他 Gullix 节点所在的虚拟网络和局域网。

明确边界：

- Gullix 虚拟 IP 只分配给运行核心并启用 TUN 的端点（如主机 A、路由器 B）；**不给网关后方的普通主机分配虚拟 IP**。
- 网关后方主机保持原有局域网 IP（如 `192.168.2.10`），通过路由与转发访问。
- **Phase 1（P4）** 已通过 `deploy/openwrt/` 提供 OpenWrt/Linux 网关安装脚本、procd 服务、fw4/nftables 转发与 MSS 限制、可选 Web 和 Linux 客户端静态路由辅助脚本。**Phase 2（P5）** 已实现自动子网路由：网关共享 LAN 网段配置（`config/gateway-settings.json`，最多 8 条，安装脚本 `--lan-cidr` 同步）、通过已认证节点控制流的 `AdvertiseRoutes`/`RequestRoutes` 通告、客户端自动安装/清理 OS 路由、按对端+CIDR 的 `lan.route` 授权、冲突检测与 Linux Web / Windows Flutter UI 入口。**P6 产品化收尾**：OpenWrt 多共享 LAN（重复 `--lan-cidr`/`--lan-cidrs`，nft 集合、UCI list、gateway-settings 对齐）、`/etc/config/gullix` UCI schema（gateway/service）、`gullix-gateway-sync` 同步助手、LuCI 配置页、opkg `.ipk` 构建脚本与 Makefile 模板、TUI 第 8 页“路由”与 `:routes` 命令；仍未在真实 OpenWrt/LuCI 硬件实测。
- 核心不提供 DHCP、DNS 或 NAT 功能，这些由路由器/系统负责。
- 客户端 A 到网关 LAN 网段的路由默认由核心自动管理（同账号默认允许；跨账号/手动信任需逐网段 `lan.route` 授权；总开关 `auto_route` 默认开启）；仍保留手工 Windows 路由命令 / Linux `client-route.sh` 作为关闭自动路由时的兼容方式。
- **Linux TUN 接口命名（P4 网关缺陷修复）**：Linux `IFNAMSIZ` 最长 15 字符；Phase 1 修复 `tun/OpenTun_linux.go`，把逻辑名 `gx-<hash>.gullix` 映射为合法接口名 `gx-<12位十六进制>`（空名字仍用内核默认，≤15 字符名字保持）。`/etc/hosts` 别名逻辑名不变。防火墙用 `iifname/oifname "gx-*"` 通配，不依赖固定接口名。

### 16.2 典型拓扑

```
主机 A（运行 Gullix 客户端，TUN 虚拟 IP 10.240.0.2）
   │ QUIC 隧道（直连/中继）
   ▼
路由器 B（OpenWrt，运行 Gullix core + TUN，虚拟 IP 10.240.0.1）
   │ br-lan 转发
   ▼
主机 C（普通设备，192.168.2.10，无 Gullix 客户端）
```

A 访问 C 的地址是 C 的局域网 IP `192.168.2.10`；C 的回包发给默认网关路由器 B，路由器 B 根据 `10.240.0.0/24` 直连路由经 Gullix TUN 送回 A。

### 16.3 OpenWrt 部署要求与 Phase 1 实现

| 项目 | Phase 1 实现 |
| --- | --- |
| 架构 | 安装脚本检测/接受 `x86_64` → amd64、`aarch64` → arm64、`armv7` → armv7，其他架构明确报错 |
| 二进制 | 静态 Go ELF（`CGO_ENABLED=0`）：`gullix-core`、`gullix-init` 必需；`gullix-web`、`gullix-tui` 可选。`install.sh` 校验 ELF 魔数、目标架构且无 `PT_INTERP`（拒绝动态链接） |
| 内核/用户依赖 | `kmod-tun`（`/dev/net/tun`）、`ip-full`/`iproute2`（`ip`）、`ca-bundle`（HTTPS 激活时）；OpenWrt fw4 网关需 `firewall4`/nftables |
| 激活/HTTPS | 使用自建激活服务时安装 `ca-bundle`；激活 Key 不在安装脚本、文档或命令行中硬编码 |
| 运行身份 | root（创建 TUN、修改路由、IPv4 forwarding 与防火墙） |
| 服务管理 | OpenWrt procd：`/etc/init.d/gullix-core`（`USE_PROCD=1`，`--data-dir ... --no-pause`，禁止 `--managed`，`respawn 3600 5 10`）；可选 `/etc/init.d/gullix-web`（`127.0.0.1:8787`、`--no-core-autostart`，关闭/重启不影响核心） |
| 安装/数据目录 | 默认 `/opt/gullix` 与 `/etc/gullix/data`（`--prefix`/`--data-dir` 可配；OpenWrt `/var` 为 tmpfs，不能用 `/var/lib/gullix` 持久化）；已有身份/Web 口令不覆盖；旧 UCI `/var/lib/gullix` 会自动迁移到 `/etc/gullix/data` |
| 打包 | `deploy/openwrt/build-package.sh` 生成 `Gullix-Gateway-<ver>-openwrt-<arch>.tar.gz`（含二进制与部署文件） |
| 文档 | `deploy/openwrt/README.md`（安装/依赖/procd/防火墙/MSS/验证/卸载/升级/客户端路由/普通 Linux/已知限制） |

Phase 1 安装流程（OpenWrt，摘录；完整说明见 `deploy/openwrt/README.md`）：

```sh
opkg update && opkg install kmod-tun ip-full ca-bundle   # 依赖（按需）
sh build-package.sh --bin-dir /opt/build/out --version <ver> --arch amd64  # 或手工把二进制与 deploy/openwrt 放同目录
sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --name LAN-B-GW [--web] [--masquerade]
```

- 安装脚本仅在数据目录 `config/core.ini` 不存在时运行 `gullix-init` 初始化身份；已有身份/口令永远不覆盖；更新安装重新运行同一脚本即可。
- 安装脚本不会自动激活账号；激活由管理员设置 `GULLIX_PORTAL_URL` 后执行 `gullix-init --dir ... --account activate`（Key 从标准输入/交互提供，不写入脚本或历史）。
- 通过 TUI/Web 建立信任连接并开启 TUN 后，实际 TUN 接口为 `gx-<12位十六进制>`。虚拟池 `/24` 中谁获得 `.1` 由核心按对端公钥顺序选出的发起方决定，网关 B 可能是 `.1` 也可能是 `.2`；必须用实际 B TUN 虚拟 IP。
- 普通 Linux（非 OpenWrt）：安装脚本检测平台并明确提示，不安装 `/etc/init.d`、不自动启动服务或 reload 防火墙；procd 模板仅写入 `/etc/gullix/procd/` 供参考，生成独立 nft 表与 sysctl 文件由管理员手工加载/配置服务管理。
- `--uninstall` 停止并移除本包服务/二进制/nft/sysctl/配置，默认保留数据目录与 Web 口令，只有显式 `--purge-data` 才删除数据目录。

### 16.4 转发、NAT 与防火墙（Phase 1 已实现）

- **IPv4 forwarding**：`install.sh --gateway` 写入 `/etc/sysctl.d/99-gullix-gateway.conf`（`net.ipv4.ip_forward=1`），OpenWrt 上立即执行 `sysctl -w net.ipv4.ip_forward=1` 并持久化。卸载只移除本包文件，不擅自回退运行值。
- **OpenWrt fw4/nftables**：渲染模板 `deploy/openwrt/gullix-gateway.nft` 到 `/etc/nftables.d/gullix-gateway.nft`。OpenWrt firewall4 上游模板在 `table inet fw4` 内执行 `include "/etc/nftables.d/*.nft"`，会随每次 fw4 启动/reload 自动加载；同时通过 `/etc/config/firewall` 的 `gullix_gateway` include（`type=script`，`/usr/share/gullix/gullix-gateway-fw4.sh`）在 fw4 `forward` 链插入精确 `gx-* -> LAN` accept。真实 fw4 会继续执行后续 base chain，仅 priority -10 的 accept 不足以放行。安装前备份 `gullix-gateway.nft`、sysctl 与 `/etc/config/firewall`；`fw4 reload`/sysctl 失败会回滚并恢复原 firewall 配置；`--no-gateway`/卸载会移除该 include。`gullix-gateway-sync apply` 会在真实 OpenWrt 上自动注册该 include。
- **转发规则**（`gullix_gateway_forward` 基链，`priority filter - 10; policy accept`，仅 IPv4 显式动作）：
  - `iifname "gx-*" oifname "<LAN_IF>" ip saddr 10.240.0.0/16 ip daddr <LAN_CIDR> accept`：仅允许 Gullix TUN → 配置 LAN 网段；
  - `iifname "<LAN_IF>" oifname "gx-*" ip daddr 10.240.0.0/16 ct state established,related accept`：LAN 回程仅放行已建立/相关流量；
  - `iifname "gx-*" drop`：拒绝其他从 Gullix TUN 进入的转发（包括 WAN/非配置接口），不把网关变成出口节点；
  - `LAN_IF`、`LAN_CIDR`、`GULLIX_SUBNET` 均为 `install.sh` 参数；`--gateway` 必须显式给 `--lan-cidr`，不会默认放行所有私网；
  - **MSS clamping**：对 `gx-* ↔ LAN_IF` 的 TCP SYN/SYN-ACK 设置 MSS 1360（TUN MTU 1400 - 40 字节 IP/TCP 头；等效于 TUN MTU 1400 下 `tcp option maxseg size set rt mtu`）。
- **默认不开启 WAN NAT/默认路由**：`--masquerade` 默认关闭；只有显式指定时才渲染 `gullix_gateway_srcnat` 链（`oifname LAN_IF ip saddr GULLIX_SUBNET ip daddr LAN_CIDR masquerade`），用于网关不是 LAN 默认网关的回程场景，且会隐藏源 IP，需评估安全影响。
- **接口名与热插拔**：核心修复后对端 TUN 接口名为 `gx-<12位hex>`，nft 使用 `iifname/oifname "gx-*"` 通配，不依赖固定 hash 或 `tunN`，无需额外 hotplug 脚本；TUN 关闭/重建后静态规则仍保留并在新接口出现时自动匹配。测试中已通过将 B 的 TUN 重命名为另一个 `gx-*` 名称验证转发继续正常。
- **普通 Linux**：同一模板渲染为带 `table inet gullix_gateway { ... }` 包装的独立表（`/etc/nftables.d/gullix-gateway.nft`），不自动接入 fw4；安装脚本明确提示并生成 sysctl 文件，管理员用 `sysctl --system` + `nft -f ...` 手工加载，并自行配置服务管理与开机加载。

### 16.5 主机 A 侧路由（Phase 2 自动路由已实现；保留手工/辅助方式）

**自动路由（Phase 2，默认）**：网关 B 在 `<data-dir>/config/gateway-settings.json` 配置 `shared_lans`（或由 `install.sh --gateway --lan-cidr` 同步）后，对已信任、在线、双方 TUN 激活且获准 `tun.join` 的对端通过控制流发送 `AdvertiseRoutes {version, gateway_ip, shared_lans}`；客户端核心校验通告网关 IP、过滤保留/无效网段后，按授权策略安装路由：
- 同激活 Key（account peer）：默认允许对端通告的每个 LAN 网段（需 `tun.join`；可在权限中逐网段加入 `deny_lan_routes` 关闭）。
- 跨 Key/手动信任：默认拒绝；需在设备权限中对该对端+CIDR 显式授予 `lan.route`（存入 `allow_lan_routes`），且 `tun.join` 必须已授权。
- 全局 `auto_route` 开关默认 true；关闭时清理自动路由并保留手动路由能力。
- Linux 使用 `ip -4 route add <CIDR> via <对端TUN虚拟IP> dev gx-*`，Windows 使用非持久 `netsh ... store=active` 绑定对端 TUN 接口；核心记录归属，只删除自己安装的路由。
- 与本地接口网段、系统已有路由、其他对端已安装路由冲突时拒绝安装并报告 `conflict`/`error`，不覆盖；自动路由不会安装默认路由。
- 对端离线/断开、TUN 关闭、权限撤销、解除信任、网关清空/移除共享网段、核心停止时自动清理；重连/恢复配置/重新授权后自动重新安装。
- 权限、状态与总开关在 Linux `gullix-web`（设置页“局域网网关与自动路由”、设备权限弹窗“对端共享局域网路由”）和 Windows Flutter（设置页总开关/状态、设备权限逐网段开关）中展示与操作。

**手工方式（关闭自动路由/排查时仍可用）**：A 在 TUN 建立后手工添加经 Gullix TUN 到 B 局域网网段的静态路由（管理员/root 权限）；**下一跳必须是 B 实际获得的 Gullix TUN 虚拟 IP**（核心按公钥顺序决定发起方，B 可能为 `.1` 或 `.2`，不要硬编码 `10.240.0.1`，用 B 上 `ip -4 addr show dev gx-*` 或客户端界面确认）：

```powershell
# Windows：<B_TUN_IP> 替换为网关 B 的 Gullix 虚拟 IP
route add 192.168.2.0 mask 255.255.255.0 <B_TUN_IP> -p
# PowerShell 按接口索引：
New-NetRoute -DestinationPrefix "192.168.2.0/24" -InterfaceIndex <GullixTUN接口索引> -NextHop <B_TUN_IP> -RouteMetric 5
route delete 192.168.2.0 mask 255.255.255.0
```

```sh
# Linux 辅助脚本（自动选择唯一的 gx-* TUN 接口；支持 --tun-if/--force/show/del）
sh client-route.sh add --lan-cidr 192.168.2.0/24 --gateway-ip <B_TUN_IP>
sh client-route.sh del --lan-cidr 192.168.2.0/24
# 等价手工命令（接口名 gx-<12位hex>）
ip route add 192.168.2.0/24 via <B_TUN_IP> dev gx-<12位hex>
```

注意：Windows 持久路由（`-p`/`New-NetRoute`）在 B 虚拟 IP 或 TUN 接口索引变化后需删除重建；Linux 路由不持久且 TUN 销毁时通常由内核自动移除，TUN 重建后需重新添加。A 侧路由只对 A 主机生效；A 所在局域网其他设备如需访问 B 局域网，需要把 A 侧也部署为 Gullix 网关。

### 16.6 网关不是 LAN 默认网关时的可选 MASQUERADE

- 若 B 是 C 的默认网关：C 回包发给 B，B 内核通过 Gullix 虚拟网段直连路由（`/24 dev gx-*`）送回 A，**无需 NAT**，C 能看到 A 的 TUN 源 IP（Phase 1 隔离测试已验证）。
- 若 B 不是 C 的默认网关：可选在 C（或原默认路由器）上把 Gullix 虚拟网段路由指向 B 的 LAN IP；或在网关 B 上显式安装 `--masquerade`：
  ```sh
  sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --masquerade
  ```
  安装脚本会额外渲染 `gullix_gateway_srcnat` 链（仅 `oifname LAN_IF`、`ip saddr GULLIX_SUBNET`、`ip daddr LAN_CIDR` 做 masquerade），C 看到的是 B 的 LAN 地址，回包经 conntrack 还原给 A。该选项**默认关闭**，会隐藏源 IP、削弱基于源地址的 LAN 访问控制，仅在需要时显式开启。
- 普通 Linux 手工等价规则可参考生成的 nft 表或使用 iptables：
  ```sh
  iptables -t nat -A POSTROUTING -s 10.240.0.0/16 -o <LAN_IF> -j MASQUERADE
  iptables -A FORWARD -i gx-+ -o <LAN_IF> -j ACCEPT
  iptables -A FORWARD -i <LAN_IF> -o gx-+ -m state --state RELATED,ESTABLISHED -j ACCEPT
  ```

### 16.7 站点到站点与全流量出口

#### 站点到站点（两侧均有网关）

- 路由器 A：`ip route add 192.168.2.0/24 dev gx-...`；
- 路由器 B：`ip route add 192.168.1.0/24 dev gx-...`；
- 两侧都开启 `ip_forward`，防火墙允许 `gullix ↔ lan`；
- 要求两侧局域网网段不冲突；
- 任一侧做 SNAT 可简化回程路由。

#### 全流量出口 / 旁路由（所有 Internet 流量走对端）

属于 Phase 3/增强能力，不是首版目标：

- 路由器使用策略路由（如 `ip rule` + 独立路由表默认路由走 `gx-...`），并配合 SNAT；
- 对端网关需要 `ip_forward`、出站 NAT/MASQUERADE 和 DNS 转发；
- 普通 Windows 客户端不具备出口网关能力，对端应为 Linux/OpenWrt 网关；
- Gullix 核心当前没有“出口节点/全局路由”配置，需要后续产品化。

### 16.8 安全要求

- 网关只对已信任且已允许 TUN（`tun.join`）的 Gullix 对端转发；未授权设备不得把网关当作跳板；跨 Key/手动信任默认拒绝 TUN，需显式授权。
- Phase 1 nft 规则只允许配置的 `gx-* ↔ LAN_IF` 与 LAN 网段转发，LAN 回程仅 `established,related`；其他从 `gx-*` 进入的转发（包括 WAN）被显式丢弃，默认不开启 MASQUERADE/默认路由/出口节点。
- 网关核心以 root 运行（TUN/路由/防火墙所需）；可选 Web 仅监听 `127.0.0.1:8787`、口令文件 600、`--no-core-autostart` 不管理核心生命周期。
- 子网路由、NAT、出口节点配置必须有明确开关与审计/文档说明，避免默认开放整个局域网；`--gateway` 必须显式给 `--lan-cidr`，`--masquerade` 默认关闭。
- Phase 2 已实现地址段冲突检测（本机接口/系统路由/其他对端路由）、自动路由清理、按对端+CIDR 的 `lan.route` 授权与通告；对端伪造/未认证/未信任/未授权通告被忽略或拒绝。网关仅向已获准 `tun.join` 且 TUN 激活的对端通告；P6 起 OpenWrt nft/UCI/gateway-settings 支持多个共享 LAN（最多 8 条），Web 保存后调用 `gullix-gateway-sync --from-conf` 同步 gateway.conf/UCI/nft 并返回警告；未配置的网段/WAN 仍被 `iifname "gx-*" drop` 拒绝。

### 16.9 后续产品化需求（Fork）与 Phase 1/2 状态

| 编号 | 需求 | 当前状态（Phase 1 + Phase 2） |
| --- | --- | --- |
| GW-1 | OpenWrt 打包：Makefile + opkg 包，按架构产出 amd64/arm64/armv7/x86，依赖 `kmod-tun`、`iproute2`、`ca-bundle` | P6 实现：`build-ipk.sh` 生成 OpenWrt gzip tar `.ipk`（debian-binary、control/data、conffiles/postinst/prerm），`Makefile` 提供 OpenWrt SDK 模板；真实 OpenWrt opkg 不接受 ar 格式，已改为 gzip tar 并在 OpenWrt 24.10.8 x86_64 VM 实测安装 |
| GW-2 | procd 初始化脚本与 UCI 配置（数据目录、激活服务地址、TUN、局域网子网、是否允许转发） | P6 实现：`/etc/config/gullix`（gateway/service）+ `gullix-gateway-sync` 同步 + LuCI 配置页/菜单/ACL；已在 OpenWrt 24.10.8/25.12.7 VM 实测 procd、UCI、LuCI 配置页 HTTP 200；真实硬件与浏览器交互提交未实测 |
| GW-3 | 核心网关模式：为每个已信任对端配置可路由的局域网网段，自动添加/清理路由（`ip route`）与接口热插拔 | Phase 2 已实现：网关共享网段配置 + 自动通告 + 客户端自动安装/清理路由（经对端 TUN）；OpenWrt 防火墙仍按 Phase 1 配置 |
| GW-4 | 子网路由通告：把本机直连私有网段通过控制面告知已信任对端并经对端授权后生效，替代手工静态路由 | Phase 2 已实现：`AdvertiseRoutes`/`RequestRoutes` + 同账号默认允许、跨账号 `lan.route` 逐网段授权 + 清理/冲突检测 |
| GW-5 | 可选出口节点模式：策略路由默认出口 + 对端转发/NAT 检测 | 未实现（后续）；仅可选 LAN 回程 MASQUERADE，不做 WAN 出口/默认路由 |
| GW-6 | 客户端/TUI 展示：本机 TUN IP、可发布网段、对端网段、转发状态与诊断 | P6 实现：Linux Web + Windows Flutter 总开关/状态/逐网段权限，TUI 第 8 页“路由”与 `:routes` 命令（TUN/共享 LAN/对端路由/自动路由开关）；老核心不支持时显示提示 |
| GW-7 | 安全默认值：跨 Key 好友默认拒绝 TUN/子网访问，需按对端、按网段显式授权 | 已实现：跨 Key 需 `tun.join` + `lan.route` 逐 CIDR；同账号默认允许可逐 CIDR 拒绝；自动路由总开关默认开启；不安装默认路由 |
| GW-8 | 自动化验证：两套 Linux 网络命名空间或虚拟机模拟 A/B/C，验证直连、路由转发、NAT、MSS 与断线清理 | Phase 1/2 均已在 BHF-b 隔离 netns + 真实核心/TUN/nft 验证（P4 转发/MSS/TUN 重建；P5 自动路由/授权/冲突/清理/重连）；P6 增加双共享 LAN netns 验证（两路由/两 LAN 主机/移除一条仅清理对应路由/无默认路由）；OpenWrt 24.10.8/25.12.7 x86_64 KVM 与 Windows BHF↔OpenWrt 已完成真实 TUN/LAN 转发复验（见 `docs/END_TO_END_VERIFICATION.md` 第 13 节）；真实 OpenWrt 硬件（非 x86 VM）仍未实测 |

### 16.10 验收标准（新增）

| 编号 | 场景 | 预期 |
| --- | --- | --- |
| AC-11 | 主机 A（Gullix 客户端）访问 B 局域网主机 C | A 添加 `192.168.2.0/24` 路由后能 ping/访问 C，C 无需安装 Gullix |
| AC-12 | B 网关重启核心 | TUN 网卡重建后防火墙/路由配置仍按规则生效，A 可重新访问 C |
| AC-13 | 未信任设备尝试经 B 网关转发 | 防火墙拒绝，不产生转发 |
| AC-14 | 站点到站点路由 | 两侧网关互加对端网段路由后，两侧局域网主机可互访 |
| AC-15 | 全流量出口（如实现） | 路由器策略路由把流量送到对端，对端可转发并返回 |
