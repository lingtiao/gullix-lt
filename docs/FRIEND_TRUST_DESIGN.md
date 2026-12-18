# Gullix 自建好友发现与信任设计文档

版本：草案 v1  
状态：待实现  
适用仓库：`lingtiao/Gullix`（fork，后续以本仓库为主）  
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

- `FR-1` 同一激活服务支持任意数量合法格式的 `GX1-<64 hex>` Key；每把 Key 对应独立账号。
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
- `FR-19` 跨 Key 好友设备：默认拒绝服务访问与 TUN；在设备详情“权限”中逐项开启：
  - TUN 组网：`tun.join` 开关；
  - 服务访问：支持按目标地址/网段、协议（TCP/UDP）、端口范围授权（沿用 proto 中 `PeerPermissionGrant` 字段语义）。
- `FR-20` 全局转发目标黑名单仍是最高优先级的硬限制；逐设备授权不能绕过全局黑名单。
- `FR-21` 权限变更立即生效：缩小权限时断开不符合新权限的现有转发/虚拟连接。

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
| `POST /api/device/account-peers` | 同账号设备列表（同 Key 自动白名单来源） |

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
- 激活 Key 不在接口响应中返回；服务端只保存 Key 的哈希或等价索引。
- 分享码使用至少 128 位随机数，只保存哈希，默认 7 天过期，可设一次性。
- 限流：按 IP/设备/账号限制好友申请、分享码创建、信任请求频率（例如每设备每分钟 10 次）。
- 拉黑与撤销立即生效，相关待处理请求批量置为 `canceled`。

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

- 设备详情 → 权限：
  - TUN 组网开关（`tun.join`）；
  - 服务访问授权：添加规则（目标地址/网段、协议、端口范围）；
  - 默认状态：同 Key 自有设备 = 全部允许；跨 Key 好友 = 全部拒绝；
  - 全局地址黑名单存在时，规则不能绕过。

---

## 10. 核心改动点

1. **发起方本地信任**：客户端在“请求信任”时先调用 `TrustPeer`；同时核心 `verifyRemoteIdentity` 中的 `locallyRequested` 参数目前未实际使用，建议修正为本地主动发起的连接放行（仍需对方验证），避免发起方被本机审批阻塞。
2. **逐设备服务访问权限**：当前 `permissions.go` 主要实现 `tun.join` 的拒绝开关，服务访问主要靠全局 `forward-blocked-addresses`。需实现按对端公钥的转发访问规则（地址/网段、协议、端口范围），默认策略区分“同账号自有设备”和“跨 Key 好友”。
3. **权限即时生效**：修改权限后检查现有转发、虚拟连接，按新策略关闭不允许的连接。
4. **审批事件增强**：`ConnEvent.meta` 可补充好友来源/备注/请求类型，客户端弹窗据此区分“新的好友申请/信任请求/普通连接请求”。
5. **核心无需感知激活 Key**：好友、分享码、离线请求均在激活服务与客户端完成；核心只处理白名单、连接与权限。

---

## 11. 安全与隐私

- 激活 Key 仅作为账号组凭据；服务端存哈希；不通过接口回显。
- 好友/分享只暴露设备名称、公钥、最后在线时间；不暴露 token、PassKey、设备地址、订阅服务内容。
- 好友申请/信任请求需要目标明确确认；拒绝不泄漏更多信息。
- 限流、审计：记录关键操作（好友申请、同意、信任、拉黑、撤销）日志，保留时间可配置。
- 设备解绑/吊销后：token 失效，后续认证失败；好友可见列表移除该设备；已有连接需手动断开（后续可加撤销即断开）。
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
- 激活服务管理后台（Key 生成/吊销、设备列表、好友/分享、审计、限流）；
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
- 核心权限：`gullix-source/Gullix-core-main/jetty_nat/permissions.go`、`forward_access.go`
- 客户端连接审批弹窗：`gullix-windows/lib/ui/connection_approval.dart`
- 激活服务本地副本：`activation-server/server.js`
- 现有安装说明：`docs/SELF_HOSTED_INSTALL.md`
