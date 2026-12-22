# Windows TUN 直连服务

Windows 客户端和核心启用 TUN 后，会为 Gullix 虚拟网段自动维护入站允许规则，使已连接且获准加入 TUN 的对端可以直接访问本机监听在非回环地址上的 TCP/UDP 服务（以及 ICMPv4 探测）。本文说明规则范围、生命周期、诊断入口、阻止规则冲突处理和已知限制。

适用范围：Windows 图形客户端（amd64、arm64）及其核心。Linux 仍为手工配置，macOS 不在本轮范围内（见“已知限制”）。

## 1. TUN 直连服务的前置条件

对端要能通过 TUN IP 直接访问本机服务，需要同时满足：

1. **两端都已开启 TUN 组网，且对端已获准使用 TUN**（`tun.join` 权限，同账号默认允许，跨账号需授权）；TUN 对端在线并已完成分配（每个对端一个独立 TUN 接口，地址属于 `10.240.0.0/16`，按对端顺序分配 `/24`，不固定 `.1`/`.2`）。
2. **服务监听在非回环地址**：绑定 `0.0.0.0`、`::` 或该 TUN 接口的本机地址。只监听 `127.0.0.1`/`::1` 的服务无法通过 TUN IP 访问，即使防火墙已放行——客户端“TUN 直连服务”会单独提示这类服务。
3. **Windows 防火墙允许该入站流量**：由核心自动维护的产品规则（见第 2 节）放行；如果防火墙里还有**启用的入站阻止规则**覆盖了该流量，阻止规则优先，仍然会失败（见第 3 节）。
4. 服务本身没有只允许回环来源的应用层限制（例如只允许 `127.0.0.1` 的 Web 服务配置）。

“发布服务”与本机的 TUN 直连是两种不同入口：

- **发布服务**（设置 → 发布服务/服务转发）走 Gullix 的授权与转发权限模型，适用于未开启 TUN 或需要显式、按设备/网段/协议/端口授权的场景；不需要服务改成监听非回环地址。
- **TUN 直连**依赖双方 TUN 授权和本机防火墙放行，服务需监听非回环地址；不改变发布服务的既有权限语义。

## 2. 产品自动维护的入站规则

规则归属明确、名称稳定，只写入本地持久存储（`PersistentStore`）：

| 规则 Name | 显示名 | 协议 | 远程地址 | 本地端口 / 程序 / Profile | 动作 |
| --- | --- | --- | --- | --- | --- |
| `Gullix-TUN-Direct-TCP` | `Gullix TUN Direct TCP` | TCP | `10.240.0.0/16` | Any / Any / Any | 入站允许，已启用 |
| `Gullix-TUN-Direct-UDP` | `Gullix TUN Direct UDP` | UDP | `10.240.0.0/16` | Any / Any / Any | 入站允许，已启用 |
| `Gullix-TUN-Direct-ICMPv4` | `Gullix TUN Direct ICMPv4` | ICMPv4 | `10.240.0.0/16` | Any / Any / Any | 入站允许，已启用 |

说明与安全含义：

- 规则仅允许**来源为 Gullix overlay（`10.240.0.0/16`）**的入站连接，不开放 WAN、公网或其他网段，不允许边缘穿越（`EdgeTraversalPolicy Block`），不添加默认路由，也不改变路由与转发行为。
- 本机端口、程序为 Any 的含义：**已连接且获准加入 TUN 的 Gullix 对端**可以访问本机任意监听在非回环地址上的 TCP/UDP 端口，以及 ICMPv4。能进入该网段的流量只能由 Gullix TUN 对端经加密隧道注入，受既有信任与 TUN 权限边界约束；但请在开启 TUN 时确认所有非回环监听的服务都是你愿意共享给这些对端的。
- 规则不针对具体进程；是否可直连取决于服务是否监听在非回环地址。对端访问什么端口由对端的实际连接决定。
- 产品不会修改或删除任何非本产品规则，包括用户或测试人员手工创建的 `Gullix TUN Inbound`、`Gullix TUN TCP 8899`、`Gullix TUN ICMPv4-In` 等规则；只按上表三个精确名称操作自己管理的规则。

### 生命周期、幂等与清理

- **应用时机**：Windows 核心在第一个 TUN 对端接口创建成功并配置好地址/路由后，自动应用这三条规则。
- **多对端并存**：核心按活跃 TUN 接口计数。第二个、第三个对端建立时不会重复创建规则；只要还有任意一个 TUN 对端活跃，规则就保留。
- **全部关闭**：最后一个 TUN 对端关闭（或核心停止、关闭 TUN 开关）时，核心按精确名称删除自己管理的三条规则。
- **幂等**：应用时若同名规则已存在且所有属性匹配，则保持不变；若缺失则创建；若属性不匹配或被禁用，则仅按该产品名称删除并重新创建。重复启动/重连不会产生重复规则。
- **异常残留**：核心被强制结束、断电或崩溃时规则可能残留。残留规则仍只对 `10.240.0.0/16` 生效；下次启动后客户端会显示“残留（stale）”状态，点击“应用 TUN 直连规则”即可清理（TUN 未开启时会清理，TUN 开启时若对端已建立会直接复用/修正）。
- **权限**：TUN 与防火墙规则都需要管理员权限。没有管理员权限时 TUN 本身无法创建，核心会返回明确错误；规则检查/应用失败会显示在状态中，不会静默宣称直连可用。

### 手工等价的恢复命令（管理员 PowerShell）

仅在需要手工恢复或核对时使用；产品自动管理时无需执行。

~~~powershell
# 查看产品规则
Get-NetFirewallRule -PolicyStore PersistentStore |
  Where-Object { $_.Name -like 'Gullix-TUN-Direct-*' } |
  ForEach-Object {
    $pf = $_ | Get-NetFirewallPortFilter
    $af = $_ | Get-NetFirewallAddressFilter
    "{0} enabled={1} action={2} dir={3} proto={4} localport={5} remote={6}" -f `
      $_.Name, $_.Enabled, $_.Action, $_.Direction, $pf.Protocol, ($pf.LocalPort -join ','), ($af.RemoteAddress -join ',')
  }

# 手工重建三条规则（与产品规则等价；产品下次应用也会复用）
'Gullix-TUN-Direct-TCP','Gullix-TUN-Direct-UDP' | ForEach-Object {
  $proto = if ($_ -like '*TCP') { 'TCP' } else { 'UDP' }
  New-NetFirewallRule -PolicyStore PersistentStore -Name $_ -DisplayName ("Gullix TUN Direct " + $proto) `
    -Description 'Managed by Gullix: allow inbound traffic from Gullix TUN overlay peers (10.240.0.0/16) only. Removed when TUN closes.' `
    -Direction Inbound -Action Allow -Enabled True -Profile Any -Protocol $proto `
    -LocalPort Any -RemoteAddress 10.240.0.0/16 -LocalAddress Any -Program Any -EdgeTraversalPolicy Block
}
New-NetFirewallRule -PolicyStore PersistentStore -Name 'Gullix-TUN-Direct-ICMPv4' -DisplayName 'Gullix TUN Direct ICMPv4' `
  -Description 'Managed by Gullix: allow inbound traffic from Gullix TUN overlay peers (10.240.0.0/16) only. Removed when TUN closes.' `
  -Direction Inbound -Action Allow -Enabled True -Profile Any -Protocol ICMPv4 `
  -LocalPort Any -RemoteAddress 10.240.0.0/16 -LocalAddress Any -Program Any -EdgeTraversalPolicy Block

# 清理产品规则（不会影响其他规则）
Remove-NetFirewallRule -PolicyStore PersistentStore -Name 'Gullix-TUN-Direct-TCP','Gullix-TUN-Direct-UDP','Gullix-TUN-Direct-ICMPv4' -ErrorAction SilentlyContinue
~~~

## 3. 阻止规则优先（Block 规则冲突）

Windows 防火墙中，**入站 Block 规则的优先级高于 Allow 规则**。如果系统里存在启用的入站阻止规则覆盖了来自 `10.240.0.0/16`（或 RemoteAddress 为 Any）的流量，自动添加的放行规则无法覆盖它，对端访问相应程序/端口仍会超时。典型例子：防火墙中针对 `python.exe` 的入站阻止规则（TCP/UDP，RemoteAddress Any，Profile Public）。

处理方式：

- 客户端的“TUN 直连服务”会列出检测到的冲突规则（名称、协议/本地端口、程序、Profile）。检测范围：`PersistentStore` 中已启用、入站、Block、协议为 任意/TCP/UDP/ICMPv4、Profile 含 Any 或 Public（TUN 接口的网络配置文件为 Public）、本地端口覆盖任意端口或具体端口、且远程地址与 `10.240.0.0/16` 有重叠的规则。
- **产品绝不会自动禁用或删除这些规则。** 需要用户在冲突对话框里逐条勾选规则，并勾选“我了解风险并确认禁用所选阻止规则”后，才调用核心将这些规则设为“已禁用”（`Set-NetFirewallRule -Enabled False`，不删除）。被禁用的规则可随时在 Windows 防火墙中重新启用。
- 风险：禁用这些规则后，对应程序/端口在其他网络（例如其他 Public/专用网络）上的防护会减弱。如果冲突规则是组织策略下发（GPO）或你希望保留的安全规则，请改由管理员处理，或改为给服务换端口/使用发布服务。
- 不属于 `PersistentStore` 的策略规则、第三方安全软件的拦截不在自动检测/禁用范围内。

核对命令（管理员 PowerShell）：

~~~powershell
Get-NetFirewallRule -PolicyStore PersistentStore -Direction Inbound -Action Block -Enabled True |
  ForEach-Object {
    $pf = $_ | Get-NetFirewallPortFilter
    $af = $_ | Get-NetFirewallAddressFilter
    $app = $_ | Get-NetFirewallApplicationFilter
    "{0} | {1} | profile={2} | {3}/{4} | remote={5} | {6}" -f `
      $_.Name, $_.DisplayName, $_.Profile, $pf.Protocol, ($pf.LocalPort -join ','), ($af.RemoteAddress -join ','), $app.Program
  }
~~~

## 4. 仅监听回环地址的服务

只监听 `127.0.0.1` 或 `::1` 的服务不会接受来自 TUN 接口的连接，放行防火墙也没有用。客户端会列出检测到的仅回环监听服务（协议、地址:端口、进程名/PID，跳过 Gullix 自身的控制端口），并提示：

- 把服务改为监听 `0.0.0.0`（或明确的 TUN/LAN 地址）；或
- 使用“发布服务”访问，无需改变监听地址。

同时会列出监听在非回环地址上的服务，便于判断哪些服务可以成为直连目标。

## 5. 客户端诊断入口（Windows 图形客户端）

路径：**设置 → TUN 直连服务**（桌面客户端设置页，位于“TUN 模式组网”和路由设置之后）。

显示内容：

- **总体状态**：`ok` / `warning` / `error` / `inactive` / `unsupported` 与摘要；
- **规则状态**：`active`（TUN 活跃且三条规则存在、启用、匹配）、`degraded`（TUN 活跃但不完整或应用失败）、`stale`（无 TUN 对端但有残留规则）、`inactive`（无 TUN 对端且无规则）、`error`（查询/应用失败）；
- **TUN 对端**：对端名称、TUN 接口名、本机 TUN IP、对端 TUN IP、网段；
- **阻止规则冲突**：见第 3 节；
- **仅回环监听服务**与**非回环监听服务**；
- **固定提示**：发布服务与 TUN 直连的区别、服务必须监听非回环地址；
- **免责声明**：以上仅为本机规则与监听状态，不代表已从对端验证可达（核心 `RemoteVerified` 始终为 `false`；客户端不会仅凭本机回环测试宣称“远端已可访问”）。

操作：

- **重新检查**：重新读取规则、监听与冲突状态；
- **应用 TUN 直连规则**：TUN 活跃时确保/修复三条产品规则；TUN 未开启时清理残留的产品规则；并刷新状态；
- **处理阻止规则…**：打开冲突对话框，逐条选择并确认风险后才禁用所选规则（不删除）。

状态按需读取（进入设置页、点击“重新检查”、修复后刷新），不会在后台周期轮询。

## 6. gRPC 接口（核心）

供客户端与高级诊断使用（本地 TLS + PassKey 鉴权，不新增外部监听）：

- `GetTunDirectStatus(NullRequest) returns (TunDirectStatusResponse)`：返回平台、是否支持自动规则、TUN 开关、对端列表、规则状态列表、规则总体状态与说明、阻止规则冲突、仅回环/非回环监听服务、总体状态、摘要、检查时间、`RemoteVerified=false` 与提示。
- `RepairTunDirect(RepairTunDirectRequest) returns (RepairTunDirectResponse)`：`DisableBlockRuleNames` 非空时必须 `ConfirmDisableBlockConflicts=true`，且名称必须是当前检测到的启用冲突规则，否则返回参数错误；只禁用不删除。随后按 TUN 活跃状态应用或清理产品规则，并返回最新状态。

旧核心不提供这两个 RPC 时，新客户端收到 `Unimplemented` 会显示“当前核心版本不支持 TUN 直连诊断，请更新核心”，不影响旧功能；旧客户端连接新核心不受影响。

## 7. 已知限制

- **Linux**：本轮没有实现自动防火墙管理，仍为手工配置（nftables/iptables/ufw/firewalld 等按本机实际方案放行来源 `10.240.0.0/16` 的所需端口）。核心在 Linux/macOS 上报告 `unsupported` 与手工配置提示。
- **macOS**：不在本轮范围，未做自动规则或诊断；仍按既有 TUN helper 与手工防火墙配置使用。
- **IPv6 overlay**：当前 overlay 仅 `10.240.0.0/16`（IPv4），未支持 IPv6 入站规则。
- **阻止规则检测**：只检测 `PersistentStore` 中的本地持久规则；不处理 GPO/Intune 下发策略与第三方安全软件拦截。
- **监听服务检测**：基于系统监听套接字快照（TCP Listen 与 UDP 端点），进程名可能因权限或进程已退出为空；无法感知应用层只允许回环来源的限制。
- **真实 OpenWrt**：不在本轮范围，OpenWrt 网关防火墙保持原样。
- **远端可达性**：状态页只反映本机规则与监听状态，不发起从对端到本机的验证连接。
- **多实例**：规则按机器统一维护（名称固定）；同一台机器上运行多个不同数据目录的 Gullix 核心且都开启 TUN 时，规则按共享名称复用，全部 TUN 关闭前不会被任一实例删除。
- Windows 安装包签名、完整人工桌面验收等仍按项目既有已知限制处理。
