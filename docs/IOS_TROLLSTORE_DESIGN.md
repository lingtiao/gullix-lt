# Gullix iOS / TrollStore 设计方案

适用环境：**越狱 iPhone / iPad + TrollStore 2，iOS 14–16.6.1（实际以测试设备为准）**。  
目标：在**不加入 Apple Developer Program**、不依赖 App Store / TestFlight 签名的前提下，通过 TrollStore 安装可用的无签名 IPA，并最终在真机上使用 Gullix TUN 组网能力。

> Phase 0 的 `gullix-windows/ios/` 工程与 `GullixTunnel` Extension 已落地；本文件记录设计、真机验证结论与后续阶段约束，不把“未签名壳”当成可用客户端。

## 1. 现状与约束

- Flutter 客户端目录名为 `gullix-windows`，当前只有 `android / linux / macos / windows / web` 平台，没有 `ios/`。
- 现有核心运行方式：
  - 桌面端：`gateway_native.dart` 通过 `Process.start('gullix-core')` 启动独立进程，再连接 `127.0.0.1:9000` gRPC。
  - Android：核心编译为 PIE 后作为 `libgullix_core.so` 放入 `nativeLibraryDir`，由 `CoreService.kt` 用 `ProcessBuilder(... --managed)` 启动；`GullixVpnService` 用 `VpnService.Builder.establish()` 取 TUN fd，经 `vpn.sock` 的 `SCM_RIGHTS` 交给核心（`tun/platform_android.go`）。
  - iOS **不允许 App 启动子进程或执行自带可执行文件**，也没有 `VpnService`；因此 Android/桌面的启动方式不能直接复用。
- 核心根 `main.go` 是 `package main`，包含 `--data-dir / --no-pause / --managed` 参数、`os.Exit`、信号监听和 `GULLIX_CORE_READY` stdout 协议，需要拆成可嵌入库。
- `tun.Device` 接口很薄（`Read / Write / Close / Name`），适合做 iOS 包桥接。
- 当前 macOS TUN 依赖 utun/privileged helper（`tun/OpenTun_darwin.go`、`mac_helper_darwin.go`）；iOS 沙箱不能直接创建 utun，应改用 NetworkExtension 的 `NEPacketTunnelProvider.packetFlow`。
- 自动路由管理器（`jetty_nat/route_manager.go`）通过 `routeOps` 调 `ip`/`netsh`；iOS 上无这些命令，也不能枚举系统路由表。
- Flutter 3.47.6 模板默认 `IPHONEOS_DEPLOYMENT_TARGET = 15.0`，需先确认设备是否 iOS 15+；若设备是 iOS 14.x，需要另行评估旧版 Flutter/Xcode 或最低版本约束。
- TrollStore 解决的是**安装与代码签名校验**，不解决上述运行载体、TUN、路由和 Flutter 工程缺失问题；但不需要 Apple Developer 账号、证书或 provisioning profile。

## 2. 方案选择

### 方案 A（推荐）：Packet Tunnel Extension + 内嵌 Go 核心

- 使用 iOS 原生 `NetworkExtension` 的 `NEPacketTunnelProvider` 作为承载核心的 Extension 进程。
- Go 核心以静态库 / XCFramework（`c-archive` 或 `gomobile bind`）嵌入 Extension，不再启动子进程。
- Swift `packetFlow` 与 Go `tun.Device` 通过进程内 socketpair 或 C 回调桥接。
- App 通过 `NETunnelProviderManager` 启动/停止 VPN；通过 loopback gRPC（或 App Group Unix socket / `sendProviderMessage`）与 Extension 内核心通信。
- 优点：符合 iOS 正规网络扩展生命周期，后台可保持隧道；UI/核心协议复用现有 gRPC；无需越狱私有权限即可工作（前提是 TrollStore 能安装带 NetworkExtension entitlement 的 appex）。
- 待真机验证：TrollStore 安装的未签名/自签 IPA 是否允许带 `com.apple.developer.networking.networkextension` 的 appex 正常启动并弹出 VPN 权限提示。

### 方案 B（备选/越狱专用）：越狱权限直跑核心 + utun

- 给 TrollStore App 写入 `platform-application` / 关闭沙箱类 entitlements，把 iOS 版 Go 核心作为 App 内可执行文件启动，直接创建 utun/路由。
- 优点：可能绕过 NetworkExtension 权限与 Extension 通信限制，更接近 Android 模式。
- 风险：强依赖越狱环境与 entitlements 是否被 amfid/内核接受；iOS 后台存活、utun 权限、路由/网络沙箱、不同越狱工具差异大；不宜作为首选。只有在方案 A 的 TrollStore entitlement 实测失败时再做小范围 PoC。

**默认按方案 A 推进**；Phase 0 真机验证不通过时再评估方案 B。

## 3. 方案 A 架构

~~~text
Gullix iOS App（Flutter Runner）
  ├─ 现有 UI / Dart 控制层（新增 Platform.isIOS 分支）
  ├─ iOS Native 插件（MethodChannel）
  │    ├─ NETunnelProviderManager：安装 VPN 配置 / startVPNTunnel / stopVPNTunnel / 状态
  │    ├─ sendProviderMessage：轻量控制或连通性探测
  │    └─ App Group 路径 / Keychain 访问
  └─ gRPC 127.0.0.1:9000（复用 core_api.proto；若沙箱限制改用 App Group Unix Socket）
        │
        ▼
Packet Tunnel Extension：GullixTunnel.appex（NEPacketTunnelProvider）
  ├─ 内嵌 Go 核心库（无子进程）
  │    ├─ 复用 QUIC / gRPC / 权限 / 自动路由策略 / peer-permissions
  │    ├─ tun/platform_ios.go：socketpair 实现的 tun.Device
  │    └─ routeOps(ios)：把共享 LAN 列表映射为 includedRoutes
  └─ Swift PacketBridge：
       packetFlow.readPackets → socketpair → Go tun.Device.Read
       Go tun.Device.Write → socketpair → packetFlow.writePackets
~~~

### 3.1 Extension 与 Bundle

- App Bundle ID：沿用现有体系 `top.t2t.gullix.gullixDesktop`。
- Extension Bundle ID：`top.t2t.gullix.gullixDesktop.tunnel`。
- Extension 类型：`com.apple.networkextension.packet-tunnel`，Principal Class 为 `PacketTunnelProvider`。
- Extension entitlement：
  - `com.apple.developer.networking.networkextension = [packet-tunnel-provider]`；
  - **`com.apple.application-identifier` 与 `com.apple.developer.team-identifier` 必须显式写入 App 与 Extension**：App 为 `<TEAM>.<App Bundle ID>`，Extension 为 `<TEAM>.<Extension Bundle ID>`，二者使用同一 team。Xcode 正常签名时这两个 key 由 provisioning profile 自动注入；`codesign --force --sign - --entitlements ...` 只会写入文件里列出的 key，TrollStore 重新签名也不会补造它们。缺少时 `nesessionmanager` 会拒绝 `sendProviderMessage` 的 IPC（日志：`process <pid> is not entitled to establish IPC with plugins of type top.t2t.gullix.gullixDesktop`），但 VPN 启停仍然正常，表现为 Ping 回调收到 nil/空响应。Phase 0 PoC 使用合成 team `GULLIXLT01`（仅用于 TrollStore 自签，不是真实 Apple team）；
  - 如需 App/Extension 共享身份与配置：App Group（例如 `group.top.t2t.gullix`），在 IPA 中写入对应 entitlement，并以真机验证 TrollStore 是否接受；
  - App 侧同样写入 Network Extensions entitlement，确保 `NETunnelProviderManager` 保存与启动 VPN 配置时通过系统检查。
- TrollStore 安装方式：未签名 IPA（`Payload/Gullix.app` 内含 `PlugIns/GullixTunnel.appex`）；在 macOS runner 上用 `codesign --force --sign - --entitlements ...` 或 `ldid -S...` 写入 ad-hoc 签名与 entitlements，再用 TrollStore 安装。

### 3.2 Go 核心库化

- 新增 `corelib`（或等价库包），提供：
  - `Start(opts) error / Stop()`；
  - `opts`：数据目录、配置文件路径、gRPC 地址、可控日志输出、TUN 回调/fd、生命周期通知；
  - 不再在库模式下调用 `os.Exit`、信号注册、stdout `GULLIX_CORE_READY`；由 Swift 调用方控制生命周期与日志。
- 原根 `main.go` 改为薄封装（桌面/Android 继续使用 `cmd/gullix-core` 或原入口），保证现有测试与构建不变。
- 使用 `GOOS=ios GOARCH=arm64 CGO_ENABLED=1` 在 macOS runner + Xcode 工具链下构建 `c-archive`（当前实现为 `libGullixCore.a` + `libGullixCore.h`；XCFramework 可在后续需要多架构/多平台复用时再包装）；在 Xcode 工程中链接并导出启动/停止/诊断 C 函数。
- 现有包基本可复用：`engine`、`jetty_nat`、`load`、`tun`、`account`；必须新增 iOS 构建 tag 文件，避免编译 macOS utun/helper 与 `os/exec` 路径。
- Phase 1 实现（`corelib`）：
  - `corelib.Runtime` 提供 `Start/Stop/Status/Done`；`Options{DataDir, DeviceName, InitIfMissing, DebugLog, DiagnosticEvents, EnableTun}`；
  - `Start` 负责切换数据目录、创建日志目录、可选创建身份（`desktopinit.Create`，已有配置绝不覆盖）、调用 `load.LoadWithOptions`；不注册进程信号、不调用 `os.Exit`、不输出 `GULLIX_CORE_READY`；
  - 桌面 `main.go` 使用同一 `corelib.Runtime`，仍保留信号、`GULLIX_CORE_READY`、stdin EOF、`--no-pause` 与 `--clock-not-before`；
  - `engine.ShutdownEngine` 停止事件发布者并清空 `CoreManager`，支持同一进程内 Stop/Start 重启；
  - `engine` 的 HTTP dispatch `CloseCore` 在嵌入模式下通过 `engine.SetCloseHandler` 调用 `corelib.Runtime.Stop`，不会从库内执行 `os.Exit`（仅在未安装 hook 的栈外用途保留旧退出路径）；
  - 状态 JSON 只含版本、数据目录、gRPC 地址、监听端口、TUN/路由/桥接计数与错误，不含私钥或 PassKey。`ioslib` 导出的 C 函数覆盖 `start/stop/status_json/tun_config_json/attach_tun/detach_tun/bridge_magic/bridge_status_json/bridge_probe/free`。

### 3.3 iOS TUN 数据面

- `tun/platform_ios.go`（构建 tag 为 iOS）实现 `tun.Device`：
  - Extension 创建 `socketpair(AF_UNIX, SOCK_DGRAM)`（或同等进程内数据通道），一端交给 Go，封装为 `iosTunDevice` 的 `Read/Write/Close/Name`；
  - Swift `PacketBridge` 从 `packetFlow.readPackets` 取原始 IPv4 包写入对端 fd；从 fd 读出 Go 写出的包交给 `packetFlow.writePackets`；
  - 不使用 macOS utun 的 4 字节地址族头；需验证 packetFlow 的包边界与 MTU（建议 PoC 只处理 IPv4，MTU 默认 1500，保留 IPv6 禁用来避免误路由）。
- `tun.OpenTun` 在 iOS 上改为返回此 `iosTunDevice`；`tun.Ready()` 与权限检查改为查询 Extension/VPN 状态。
- Phase 1 实际实现：
  - Extension 进程内只有一个 `AF_UNIX`/`SOCK_DGRAM` socketpair；Go 侧为每个协商 peer 创建虚拟 `tun.Device`（类似 Android 单 VPN fd 模型），通过共享 socketpair 复用 `packetFlow`；
  - OS→Go：源地址为本机虚拟地址 `10.255.255.254`，按目的 IP 匹配 peer 远端虚拟 IP 或已安装的共享 LAN 路由，改写源地址为该 peer 的本地虚拟 IP；
  - Go→OS：目的地址为该 peer 本地虚拟 IP 时改写为 `10.255.255.254` 后写入 socketpair；
  - 仅处理 IPv4；Swift 侧使用 `SO_NOSIGPIPE` 和 `MSG_DONTWAIT`，Go 侧使用 64 KiB 包缓冲；不写 `/etc/hosts`，`HostAliases = false`；
  - `GullixPacketBridge` 计数（packetFlow 收/发、socketpair 收/发、丢弃、probe echo）通过 `bridgeStatus`/`bridgeTest` 返回。
  - Xcode 链接需要同时加 `-lresolv`（Go `net` 在 iOS 使用 `res_9_ninit/nsearch/nclose`）；`add_tunnel_target.rb` 把它加入 Extension 的 `OTHER_LDFLAGS`。
  - CI 构建步骤校验 `libGullixCore.a`/`libGullixCore.h`、`gullix_core_start` 符号，打包步骤校验 Extension 内的 `ios-corelib-phase1-1`、`entitlements-fix-1` 字符串以及既有 entitlements。
- `HostManager`：iOS 不允许写 `/etc/hosts`，`AddHost/RemoveHost` 在 iOS 上做空操作；UI/日志不要依赖主机名别名，直接使用虚拟 IP 或节点名。

### 3.4 路由与 `NEPacketTunnelNetworkSettings`

iOS 不能执行 `ip route`，也不能读取完整系统路由表；需要单独的 `routeOps` 实现：

- 虚拟网卡配置：
  - `NEPacketTunnelNetworkSettings(tunnelRemoteAddress:)`；
  - `NEIPv4Settings`：地址为本机虚拟 IP（如 `10.240.0.x`），子网掩码 `255.255.255.0`；
  - `includedRoutes` = `10.240.0.0/24`（Gullix 虚拟网段）+ 已被授权且 advertised 的共享 LAN CIDR；
  - **不得**添加默认路由 `0.0.0.0/0`，不配置 WAN/全流量出口；不设置 DNS（避免 DNS 泄漏/劫持）。
- 动态更新：
  - 核心收到网关共享网段广告、权限变化、auto_route 开关变化、共享配置移除时，计算新的 includedRoutes 列表；
  - Extension 在需要时重新调用 `setTunnelNetworkSettings` 应用新路由；变更期间不结束隧道。
- `routeOps`（iOS）：
  - `AddRoute / DeleteRoute` 维护虚拟路由集合，不调用外部命令；
  - `ListInterfaceNetworks / ListRouteNetworks` 返回虚拟网段与自身路由（不做系统路由枚举）；
  - 冲突检测只能覆盖：保留/默认/自网段、其他 peer 已管理路由、includedRoutes 内部重叠；无法检测与 iOS 本机其他网络的冲突，需在 UI 状态中明确说明；
  - `auto_route=false` 时移除共享 LAN 的 includedRoutes（仅保留虚拟网段或按产品规则处理）；手动编辑路由在 iOS 上无系统命令入口，可先不提供或由 UI 管理虚拟 includedRoutes。
- 关闭 TUN / 停止 VPN：Extension 停止、释放 packetFlow/socketpair、核心 Stop；下次启动重新评估路由。
- Phase 1 实际实现：
  - `NEIPv4Settings` 地址为 `10.255.255.254`，子网掩码 `255.255.255.0`；该地址**必须位于 `10.240.0.0/16` overlay 之外**：Phase 2 真机首次建立 TUN 时，iOS 接口占用 `10.240.0.0/24` 导致核心 `FindAvailableIPPool` 跳过该网段并分配 `10.240.1.0/24`，而必须保持的 `includedRoutes=["10.240.0.0/24"]` 无法覆盖它，TUN 无法转发；改为 overlay 外地址后，首个 peer 会正常分配 `10.240.0.0/24`；
  - Extension 启动时先设置 `10.240.0.0/24` 的基础路由；核心启动后每 2 秒轮询 `gullix_core_tun_config_json()`，仅在 `includedRoutes` 变化时重新调用 `setTunnelNetworkSettings`；
  - `tun/managed_routes_ios.go` 用内存虚拟路由集合实现 `AddPeerRoute/DeletePeerRoute/ListRouteNetworks/ListInterfaceNetworks`，`virtual_routes.go` 提供 `IncludedRoutesFor` 纯函数与 `auto_route` 相关的字段；
  - 初始/刷新都强制包含 `10.240.0.0/24`，拒绝 `/0`、保留网段和 `10.240.0.0/16` 重叠项；路由状态包含 `routeBackend/routeConflictScope/routeLimitation`；
  - 已知限制：核心 TUN 地址池是 `10.240.0.0/16`，而 iOS `includedRoutes` 目前只覆盖 `10.240.0.0/24`；多 peer 被分配到该 `/24` 之外的子网时不可达，需在 Phase 2 评估改为 `/16` 或按 peer 动态 includedRoutes。

### 3.5 App ↔ Extension 与管控面

- 首次使用：App 通过 `NETunnelProviderManager` 创建 `NETunnelProviderProtocol`，设置 `providerBundleIdentifier = top.t2t.gullix.gullixDesktop.tunnel`，`serverAddress = "Gullix"`；保存后调用 `startVPNTunnel()`，系统弹出 VPN 配置授权提示。
- 核心运行位置：推荐由 Extension 持有唯一 Go 核心实例，保证 App 挂起后 QUIC/TUN 仍存活；TUN 未开启时是否允许仅运行核心需 PoC 验证：
  - 优先方案：App 启动时即启动 Packet Tunnel Extension（此时可只用 `10.240.0.0/24`，不安装 LAN 路由），让核心常驻；TUN 开关只控制是否捕获/处理 LAN 路由；
  - 若 iOS 不允许无隧道设置常驻，则明确产品行为：关闭 TUN 即停止核心/连接（与桌面不同），在 UI 中提示。
- 控制面候选：
  1. **Loopback gRPC**（首选）：核心在 Extension 内监听 `127.0.0.1:9000`；App 侧 Dart gRPC 客户端改写连接地址即可复用全部 API；需要 PoC 验证 iOS Extension↔App 回环访问。
  2. **App Group Unix Domain Socket**：用共享容器内 UDS 传递 gRPC/HTTP2 或自定义桥；Dart gRPC 需确认 UDS 支持，必要时用原生代理。
  3. **`sendProviderMessage`**：用于启动/停止/状态/Ping 等少量控制，不承载全部 gRPC 方法。
- 状态显示：App 使用 `NETunnelProviderManager.connection.status` + 核心返回的 TUN/路由状态；VPN 未授权、Extension 未启动、旧版本核心等错误需明确提示。

### 3.5.1 Phase 1 管控命令

- App `gullix/ios_poc` 新增：`coreStatus`、`coreStart`、`coreStop`、`routeTest`、`bridgeTest`；Ping 仍保持 Phase 0 返回格式。
- Extension `handleAppMessage` 识别：`coreStatus`、`coreStart`、`coreStop`、`routeTest`、`bridgeTest`、`bridgeStatus`；其余消息按原 Ping 逻辑处理。
- Extension `startTunnel` 自动启动嵌入式核心；核心启动失败不会让 VPN 连接失败，错误通过 `coreStatus` 返回，便于真机诊断。
- Extension `stopTunnel` 按顺序停止核心、分离 Go 侧 packet bridge、关闭 Swift 侧 socketpair，并清理虚拟路由。
- C API（`ioslib`）导出：`gullix_core_start/stop/status_json/tun_config_json/attach_tun/detach_tun/bridge_magic/bridge_status_json/bridge_probe/free`；所有返回字符串由 Swift 调用 `gullix_core_free` 释放。
- Loopback gRPC App→Extension 仍作为 Phase 2 候选；Phase 1 只通过 `coreStatus` 报告 gRPC 地址与监听结果，不做 Dart gRPC 客户端探测。

### 3.5.2 Phase 2 控制面与正式客户端接入

- App Group：`group.top.t2t.gullix.gullixDesktop` 已写入 Runner 与 Extension 的 entitlements；Swift `GullixStorage` 优先解析 `<group>/Library/Application Support/Gullix`。Extension 首次启动时若共享目录尚无 `config/core.ini`，会把 Phase 1 私有容器中的 `config` 目录复制到共享目录以保留已有身份；若共享配置存在但无身份，则回退到私有目录并记录原因，不覆盖任何文件。App 无法访问 Extension 私有目录时，使用 provider IPC 回退。
- App 入口：正式构建使用 `lib/main.dart`（`-t lib/main.dart`），保留 `lib/main_ios_poc.dart` 作为 Phase 0/1 诊断入口。原生频道保留 `gullix/ios_poc`，新增正式 `gullix/ios`；两者共用 AppDelegate handler，并保留 Phase 0 的 Ping 和 C-API 诊断命令。
- 原生方法：`status`、`start`（可带 `deviceName`）、`stop`、`storageInfo`、`providerRequest`（任意 provider 消息与超时）、`openSettings`，以及 PoC 的 `ping/coreStatus/coreStart/coreStop/routeTest/bridgeTest/version`。
- Extension provider 新增：`storageInfo`、`controlInfo`（含本地控制 PassKey/证书，仅供 App 内部使用，DTO 不写日志）、`bridgeStatus`、JSON `{"cmd":"account", ...}` 账号操作。`ioslib` 新增 C API `gullix_control_info_json`、`gullix_account_action_json`，账号动作在 Extension 进程内复用 `account.Client`（activate/check/peers/unbind/friend/share/trust），不再启动 `gullix-init` 子进程；Portal URL 优先取 App 传入的自定义值，否则读共享 `config/account-service-url`。
- 正式 `NativeGateway` 的 iOS 分支：
  - `discover()` 优先读取 App Group 共享文件；App Group 不可用时通过 `storageInfo` provider 回退，不把 App 私有目录当作核心目录；
  - `createIdentity(name)` 通过启动 Tunnel（`providerConfiguration.deviceName`）让 Extension 自动创建身份；已有身份不覆盖（App Group/私有目录迁移保留）；
  - `activate/unbindAccount/refreshAccountPeers/friend/share/trust` 在 iOS 走 provider JSON；激活与解绑在需要时先启动 Extension；
  - `start()` 启动/恢复 Packet Tunnel，等待 VPN connected 与核心 running，再通过 loopback gRPC（ControlInfo 提供 PassKey/证书和地址）调用现有 `CoreEngineClient`；`stop()` 停止 Packet Tunnel；`refresh()` 在 VPN 未连接时抛 `CoreIdle`；
  - UI 使用统一的移动布局（`android || ios`），Android 专属文字/按钮按平台区分；TUN 在 iOS 上随 Packet Tunnel 运行，设置页显示状态并禁用单独关闭开关，停止核心/Tunnel 即关闭 TUN；自动路由与权限页面继续通过 gRPC 工作。
- 账号激活仍按现有产品流程（`requireActivation=true`）；没有激活 Key 时不通过 UI 启动核心。设置页新增 iOS 诊断面板，可采集 App Group/VPN/Extension `storageInfo`/`coreStatus`/`routeTest`/`bridgeTest`，并通过 `controlInfo` 发起最小 loopback gRPC `GetVersion`/`GetViewInfo` 探针；诊断面板不显示私钥或 PassKey，诊断启动/停止按钮不代替正式引导与激活流程。
- 尚未实现/待验证：身份文件导入（从外部容器导入）未在 iOS UI 提供；真机 App Group 权限和 loopback gRPC 可用性需复测，失败时依据日志回退到 provider-only 路径。

### 3.6 身份、配置与数据

- 数据目录：Phase 1 使用扩展私有 `Application Support/Gullix`；Phase 2 优先使用 App Group 容器 `<group>/Library/Application Support/Gullix`，失败时回退到私有目录。Go 以 `os.Chdir` 进入该目录并自动初始化核心配置/身份，已有身份不覆盖；App 与 Extension 共享同一 `core.ini`、账号凭据和路由设置，私有目录回退时 App 只能通过 provider IPC 读取/操作。
- 身份名称：首次创建身份时由 App 通过 `providerConfiguration.deviceName` 传入；已有身份保持原名，常驻改名通过既有 gRPC `UpdateConfig` 完成。
- 私钥保护：核心身份私钥仍由 Go 以 0600 文件权限保存在数据目录，未迁移到 Keychain；"私钥与 PassKey 不进入日志/UI 诊断 JSON"是当前硬约束，Keychain 包装留待 Phase 3。
- 不修改系统 `/etc/hosts`、不请求系统级 root 文件；TUN 设置由 Extension 管理。
- 账户激活/HTTPS、灯塔发现与现有账户服务 URL 逻辑复用 Go 核心；iOS 账号操作经 Extension provider 使用同一 `account.Client`，不依赖 App 侧文件写权限或 `gullix-init` 子进程。

### 3.7 Flutter 客户端改造

- 用 `flutter create --platforms=ios` 生成标准 `ios/` 工程（Flutter 3.47 使用 `UIScene`/`SceneDelegate`，沿用生成的 `AppDelegate.swift` + `SceneDelegate.swift`）。
- 新增 Swift 原生插件/通道（如 `gullix/ios`）：
  - `vpnStatus` / `startVpn` / `stopVpn` / `sendProviderMessage` / `dataDir`；
  - 不暴露任何密钥到日志或 UI。
- 正式入口 `lib/main.dart` 可以在 iOS 启动；桌面初始化 `initializeDesktop` 在 iOS 直接返回，`window_manager`/`tray_manager`/`launch_at_startup` 调用均按 `Platform.isIOS` 守卫；`openDataDirectory`、系统自启动、窗口控制等桌面动作在 iOS 为空操作。
- Dart `NativeGateway` 使用 `Platform.isIOS` 分支（支持注入 `iosRuntimeOverride/iosModeOverride` 单测）：不调用 `Process.start`；先通过 `gullix/ios` 启动/检查 Packet Tunnel，再连接 gRPC；`ownsProcess` 反映 VPN/Tunnel 活跃状态；`gateway.demo`、`coreAutoStartSupported`、`restarts` 等按 iOS 语义处理。
- iOS UI 使用移动布局（底部导航），保留设备列表、权限、自动路由、TUN/路由设置页；Android 专属电池设置/VPN 设置按钮不显示，iOS 显示系统设置入口；TUN 开关在 iOS 为只读显示（随 Packet Tunnel 生命周期）。
- 测试：新增 `test/ios_gateway_test.dart` 覆盖 App Group 直接发现、provider 回退身份创建、provider 账号激活、`coreVersion` provider 回退（不启动本地进程）；桌面/Android 原有 gateway 测试保持通过。

## 4. TrollStore 打包与分发

- 构建机：GitHub Actions `macos-15` runner（安装 Flutter 3.47.6 + Xcode 工具链；无需 Apple 签名证书）。
- 构建步骤：
  1. `flutter pub get`；
  2. Ruby `xcodeproj` 脚本在 `Runner.xcodeproj` 中新增 `GullixTunnel` app-extension target（含 `NetworkExtension.framework`、Info.plist、entitlements、Embed App Extensions copy phase）；
  3. `flutter build ios --release --no-codesign -t <entry>` 或 xcodebuild archive（无签名）；
  4. 后处理：为 Extension/App 写入 entitlements（`codesign --force --sign - --entitlements ...` 或 `ldid -S...`），签名内嵌 framework；
  5. 打包 `Payload/Gullix.app` → `Gullix-26.3.0-ios-trollstore-poc.ipa`（Phase 1 PoC，保留）或 `Gullix-26.3.0-ios-trollstore.ipa`（Phase 2 正式 App），生成 `.sha256`，上传 GitHub Release 与 Actions artifact；
  6. 真机用 TrollStore 安装 IPA；检查 VPN 权限弹窗、Extension 启动、Ping 返回。
- Phase 2 新增独立 workflow `.github/workflows/ios-trollstore.yml`，由 `ios-p2-*` tag 触发，构建 `-t lib/main.dart`，资产名为 `Gullix-26.3.0-ios-trollstore.ipa` 和 `.ipa.sha256`，**不覆盖** Phase 1 的 PoC 资产。CI 同时校验 App Group、`application-identifier`/team、network extension、Go 核心标记、正式 gateway 标记和签名后 entitlements。
- 注意：
  - TrollStore 能绕过普通安装签名，但 **NetworkExtension entitlement 是否被系统接受、appex 是否能启动仍需真机实测**；
  - Phase 0 真机结论（iOS 16.6.1 / TrollStore 2）：安装、NetworkExtension entitlement、VPN 启动与状态均通过；最初 Ping 空响应的根因是自签时缺少 `com.apple.application-identifier` / `com.apple.developer.team-identifier`，导致 `nesessionmanager` 拒绝 App→Extension 的 provider IPC，与主线程调用、`handleAppMessage` 实现或 bundle id 无关。CI 现在会校验 App 与 Extension 的这两个 key 及 team 一致性；
  - 若 TrollStore 下 Extension 无法启动，记录具体错误并评估方案 B（越狱直跑），不得把 UI 壳宣称为可用；
  - IPA 目标最低 iOS 版本随 Flutter 工程（当前模板为 15.0）；用户设备若为 iOS 14.x，需要单独确认降级方案。

## 5. 分阶段路线与验收

| 阶段 | 内容 | 交付/验收 |
| --- | --- | --- |
| Phase 0：TrollStore PoC 壳 | Flutter iOS Runner + 最小 `GullixTunnel` Extension + `NETunnelProviderManager` 启停 + `sendProviderMessage` Ping + 无签名 IPA 打包上传 | 用户用 TrollStore 真机安装成功；能弹出 VPN 权限；Extension 启动并 Ping 通；确认 NetworkExtension entitlement 在设备上可用/或明确失败原因 |
| Phase 1：Go 核心库化与 iOS 适配 | 抽取 `corelib`、删除库模式 `os.Exit`/信号依赖、新增 `tun/platform_ios.go`、`routeOps(ios)`、构建 c-archive、单元/交叉编译回归 | Go 全部既有测试通过；macOS runner 产出可链接 `libGullixCore.a`+`libGullixCore.h`；基础 QUIC/gRPC 在 Extension 内启动；socketpair 收发与路由映射测试 |
| Phase 2：Flutter App 集成 | iOS Native 插件、`NativeGateway` iOS 分支、App Group/身份/配置、VPN 授权与状态 UI、auto_route/权限页面复用 | 真机 App 可启动核心、创建/导入身份、连接另一节点；TUN 开启后可 ping 虚拟 IP/共享 LAN；关闭/重连清理路由 |
| Phase 3：稳定性与发布 | 后台存活、网络切换、路由更新、旧核心/错误提示、TrollStore IPA 发布到 GitHub Release、文档/手工验收指南 | 真机 E2E（iPhone↔Linux/Windows/OpenWrt 节点）通过；异常退出/重连可恢复；无默认路由/WAN 泄漏；记录已知限制 |

## 6. 风险与待确认项

1. **TrollStore + NetworkExtension**：Phase 0 已在 iPhone 15,3 / iOS 16.6.1 / TrollStore 2 验证安装、VPN 启动、`application-identifier`/team entitlement 与 `sendProviderMessage` Ping；Phase 1 重新安装新 IPA 后需复验并检查 Extension 内 Go 核心/包桥/路由状态。
2. **App↔Extension 通信**：loopback gRPC 在 iOS Extension/容器 App 间的可用性与端口冲突；不支持时需 App Group UDS 或原生代理。
3. **后台与生命周期**：Extension 在锁屏/切后台时的存活、QUIC 长连接、iOS 对 VPN 扩展内存/CPU 限制；纯核心常驻（未真正建立 TUN）是否需要系统允许。
4. **包桥接**：`packetFlow` 原始 IP 包与 Go `tun.Device` 的包边界、MTU、IPv6 处理；socketpair 缓冲与丢包行为。
5. **路由语义**：iOS 不能枚举/修改系统路由表，冲突检测能力弱于 Linux/Windows；`auto_route` 与手动路由的 UI 语义需产品确认。
6. **Flutter/iOS 版本**：Flutter 3.47 默认 iOS 15.0；用户设备实际 iOS 版本（14–16.6.1 中具体哪一版）决定最低版本与构建链。
7. **加密合规与审核**：如未来上 App Store 需声明加密与 VPN 用途；纯 TrollStore 分发则绕过商店审核，但仍需保证本地安全（私钥保护、日志脱敏）。

## 7. 下一步

Phase 2 代码、构建链路和发布时间线已实现（`ios-p2-*`、正式入口、App Group/控制面/诊断）。下一步需在用户真机复验：安装新 IPA → 查看 App Group/VPN 状态 → 创建/激活身份或使用本地测试路径 → gRPC 连接 → routeTest/bridgeTest → 如有可达测试 peer 再验证真实 TUN/共享 LAN。当前 iPhone 在最终阶段不可达（Ping/SSH 超时），且真实 TUN 验证需要测试 activation/peer 方案；在没有这些信息前，不将空隧道探针当作真实流量通过。

需要用户确认/确认：
- 提供可达的测试 peer（地址、公钥、权限/共享 LAN 配置），且不使用生产激活/灯塔/生产 state；
- 如需真实 TUN 验证但无激活 Key，确认是否允许使用临时本地诊断/无激活测试构建；
- 是否能配合安装 PoC IPA、授权 VPN 配置并回报错误日志/截图；
- 如 Phase 0 失败，是否接受测试方案 B（越狱直跑 + utun）。
