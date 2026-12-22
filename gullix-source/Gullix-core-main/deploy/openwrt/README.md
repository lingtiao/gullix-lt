# Gullix OpenWrt / Linux 局域网网关部署（Phase 1 + Phase 2 + P6 产品化收尾）

本目录提供 OpenWrt 软路由 / 常驻 Linux 网关部署资料：让运行 Gullix 网关（B）的局域网（例如 `192.168.2.0/24`）通过 Gullix TUN 暴露给已建立连接且已获授权的远端节点（A），A 访问局域网内主机 C 时无需在 C 上安装 Gullix。

> **当前范围**：Phase 1 的 procd/fw4/MSS/手工 `client-route.sh` 仍完全保留；**Phase 2 已实现自动子网路由**——网关通过已认证节点通道通告共享 LAN 网段，客户端默认自动添加/清理经对端 TUN 的 OS 路由（同账号默认允许；跨账号/手动信任需在设备权限中逐网段授权 `lan.route`）；Linux Web 与 Windows Flutter 客户端提供授权/展示/总开关。仍**不包含**出口节点/全流量 WAN、DHCP/DNS、macOS 支持、自动 DNS 或默认路由。网关默认不做 WAN 出站 NAT，不把整机变成出口节点。

## 1. 拓扑与前提

```
主机 A（Windows/Linux，Gullix 客户端，启用 TUN，虚拟 IP 例如 10.240.0.2）
   │ Gullix QUIC 隧道（直连/中继；A 与 B 已互相信任并建立连接）
   ▼
网关 B（OpenWrt 或普通 Linux，gullix-core + TUN，虚拟 IP 例如 10.240.0.1）
   │ br-lan / LAN 接口转发（仅配置的 LAN 网段）
   ▼
主机 C（192.168.2.10，不安装 Gullix）
```

前提条件：

- A、B 均已激活并建立连接；A 与 B 均开启 TUN（核心配置 `TunConfig` 或客户端界面）。
- **B 允许 A 使用 TUN 组网**：同账号设备默认允许；跨账号/手动信任默认拒绝，必须在设备权限中显式允许 TUN（`tun.join`）。
- 网关 B 的 TUN 已创建并分配到虚拟 IP（例如 `10.240.x.1/24`）。核心创建 TUN 时 MTU 固定为 1400。
- 网关 B 已完成本目录的网关转发/防火墙配置（`install.sh --gateway ...`）。
- 主机 C 的防火墙允许来自 A 虚拟子网的 ICMP/TCP/UDP 入站；C 的回程路径见第 6 节（B 是 C 的默认网关时无需 NAT）。
- 仅转发配置的 LAN 网段；**不转发到 WAN**。只有已连接且已获授权 TUN 的对端流量会进入 Gullix TUN。

### 1.1 Linux TUN 接口命名（核心最小修复说明）

Linux `IFNAMSIZ` 为 16 字节（含结尾 NUL），最长接口名 15 字符；旧逻辑未把逻辑名 `gx-<hash>.gullix`（40+ 字符）传给内核，实际得到的是内核顺序分配的 `tun0`、`tun1` 等，导致网关防火墙无法安全地只匹配 Gullix 接口。

P4 Phase 1 对 `tun/OpenTun_linux.go` 做了最小修复：传给 `OpenTun/OpenPeer` 的逻辑名会映射为合法接口名：

- 对端 TUN（逻辑名 `gx-<32位十六进制>.gullix`）→ 接口名 **`gx-<12位十六进制>`**（15 字符，稳定、可按对端区分）；
- 长度 <= 15 的普通名字保持原样；其他超长名字 → `gx-<12位哈希>`；
- 空名字（测试等）仍使用内核默认 `tunN`；
- 核心添加到 `/etc/hosts` 的别名逻辑名不变。

因此防火墙规则只需匹配后缀/前缀 `gx-*`，不再依赖启动顺序或固定的 `tunN`。核心重启后同名对端接口名一般保持稳定；即使接口被重建，规则也通过 `iifname/oifname "gx-*"` 自动匹配。**注意**：A 侧手工静态路由若指定了 `--tun-if`，TUN 重建后如接口名变化需要重新添加（不指定时 `client-route.sh` 会自动选择唯一的 `gx-*` 接口）。

## 2. 目录内容

| 文件 | 说明 |
| --- | --- |
| `install.sh` | OpenWrt（ash/BusyBox sh）与普通 Linux 安装/更新/卸载脚本；校验架构/静态 ELF、安装二进制、初始化身份、procd 脚本、网关防火墙/sysctl、备份/回滚 |
| `gullix-core.init` | 核心 procd 服务模板（`USE_PROCD=1`，`--data-dir ... --no-pause`，禁止 `--managed`） |
| `gullix-web.init` | 可选 Web 控制台 procd 服务模板（回环 `127.0.0.1:8787`，`--no-core-autostart`，不管理核心生命周期） |
| `gullix-gateway.nft` | 网关 nftables 模板：OpenWrt 由 fw4 自动 include；普通 Linux 渲染为独立表 |
| `client-route.sh` | Linux 客户端 A 的 Phase 1 静态路由辅助脚本（add/del/show） |
| `build-package.sh` | 把已有静态二进制与本目录资料打包为 `Gullix-Gateway-<ver>-openwrt-<arch>.tar.gz` |
| `gateway-common.sh` | UCI 解析/写入、LAN CIDR 校验（与核心规则一致的保留/TUN 重叠/上限检查）、JSON 辅助，由 install/sync 共用 |
| `gullix-gateway-sync.sh` | 安装为 `/usr/sbin/gullix-gateway-sync`：UCI ↔ gateway.conf/gateway-settings.json/nft/sysctl 同步，校验 nft、注册 fw4 include、reload fw4；支持 `--from-conf`、`--no-restart` |
| `gullix-gateway-fw4.sh` | 安装为 `/usr/share/gullix/gullix-gateway-fw4.sh`：fw4 `type=script` include，在 fw4 `forward` 链中插入共享 LAN 的精确 accept（真实 fw4 会继续执行后续 base chain，仅靠 priority -10 accept 不足以放行） |
| `gullix.config.default` | `/etc/config/gullix` 的 UCI 默认配置（gateway/service 两节，作为 opkg conffile） |
| `gullix-core.init` / `gullix-web.init` | procd 模板；核心启动前会调用 gateway-sync 同步 UCI 配置 |
| `build-ipk.sh` | 用预编译静态二进制与本目录资料构建可验证的 OpenWrt `.ipk`（gzip 压缩 tar，含 debian-binary/control/data） |
| `Makefile` | OpenWrt SDK 包定义模板（`GULLIX_BIN_DIR` 指向预编译二进制目录） |
| `test.sh` | BHF-b/本地可运行的 staging 安装、UCI 同步、nft 语法、ipk、LuCI 静态检查 |
| `luci/` | LuCI JS 配置页、菜单与 rpcd ACL（OpenWrt 22.03+；未在真实 LuCI 硬件实测） |
| `ipk/` 与 `client-route.sh` | ipk 构建辅助/客户端手工静态路由助手 |

## 3. 依赖与架构

- 支持架构映射：`x86_64` → `amd64`、`aarch64` → `arm64`、`armv7` → `armv7`（不支持的其他架构会明确报错）。
- 二进制：`gullix-core`、`gullix-init` 必需；`gullix-web`（启用 `--web` 时需要）、`gullix-tui` 可选。必须是 `CGO_ENABLED=0` 静态 Go ELF。安装脚本会校验 ELF 魔数、目标架构且不存在 `PT_INTERP`（动态链接二进制会被拒绝）。
- 不要求 Node/npm。
- **OpenWrt 依赖**：
  - `kmod-tun`（提供 `/dev/net/tun`；OpenWrt 默认未装）
  - `ip-full` 或 `iproute2`（`ip` 命令；TUN 配置/路由需要）
  - `firewall4` / fw4（nftables；OpenWrt 22.03+ 默认）
  - 使用 HTTPS 激活服务时：`ca-bundle`
  - 建议安装（OpenWrt 24.10 及更早，opkg）：`opkg update && opkg install kmod-tun ip-full ca-bundle`
  - 使用 LuCI 或 Web 控制台时安装 `luci`（24.10 及更早）或 `luci-base`/`luci`（25.12+）。
  - OpenWrt 25.12+ 使用 apk 包管理器：`apk update && apk add kmod-tun ip-full ca-bundle luci`
- **普通 Linux 依赖**：`/dev/net/tun`、`iproute2`、`nftables`；服务管理需自行使用 systemd 或其他方式。
- 运行身份：**root**（创建 TUN、设置路由、开启 IPv4 forwarding、配置防火墙）。root 权限风险见第 9 节。
- **数据目录**：OpenWrt 的 `/var` 指向 tmpfs，网关默认数据目录使用 `/etc/gullix/data`（身份 `config/core.ini`、账号凭据、网关设置与日志），避免重启丢失；普通 Linux 网关也使用同一持久默认值，可用 `--data-dir` 覆盖。已有 UCI 中的自定义 `service.data_dir` 会被保留；若旧 UCI 仍为 `/var/lib/gullix`，安装脚本与包 postinst 会迁移到 `/etc/gullix/data` 并更新 UCI（显式 `--data-dir` 除外）。

- Web 控制台只监听 `127.0.0.1:8787`；如需远程访问请通过 SSH 端口转发，不要直接暴露到 WAN。

## 4. 打包与安装

### 4.1 准备部署包

可直接使用现有 Linux 静态二进制构建产物（例如 BHF-b 的 `/opt/build/out` 中 `gullix-core-linux`、`gullix-init-linux`、`gullix-web-linux`、`gullix-tui-linux`）打包：

```sh
cd deploy/openwrt
sh build-package.sh --bin-dir /opt/build/out --version 0.7.5 --arch amd64 --out-dir /opt/build/out
```

得到 `Gullix-Gateway-0.7.5-openwrt-amd64.tar.gz`。也可以把二进制按 `gullix-core`、`gullix-init` 等名字和本目录脚本放在同一目录，直接在该目录运行 `install.sh`（脚本默认从自身所在目录读取二进制）。

构建 OpenWrt opkg `.ipk`（无需 OpenWrt SDK；需 tar/gzip）：

```sh
sh build-ipk.sh --bin-dir /opt/build/out --version 0.7.5 --arch amd64 --out-dir /opt/build/out
# 输出 Gullix-Gateway-0.7.5-openwrt-amd64.ipk；control 的 Architecture 默认映射
#   amd64 -> x86_64, arm64 -> aarch64_generic, armv7 -> arm_cortex-a7_neon-vfpv4
# 可用 --opkg-arch 覆盖为目标固件架构。
```

OpenWrt 25.12+ 使用 apk 包管理器，需要同名 `.apk` 资产（Gullix 不内置签名，安装本地产物需 `--allow-untrusted`）：

```sh
# 需要 OpenWrt 25.12 SDK 的 staging_dir/host/bin/apk（带 mkpkg 命令）
sh build-apk.sh --ipk /opt/build/out/Gullix-Gateway-0.7.5-openwrt-amd64.ipk \
  --version 0.7.5 --arch amd64 --out-dir /opt/build/out \
  --apk-tool /path/to/openwrt-sdk/staging_dir/host/bin/apk
# 输出 Gullix-Gateway-0.7.5-openwrt-amd64.apk
```

`build-apk.sh` 复用 `build-ipk.sh` 生成的 payload/control，按 OpenWrt 25.12 的 apk-tools v3 ADB 格式打包；`build-ipk.sh` 仍用于 OpenWrt 24.10 及更早的 opkg。

OpenWrt SDK 包定义见 `Makefile`；将本目录作为包目录并把 `GULLIX_BIN_DIR` 指到对应架构的静态二进制目录（或直接用上面的 `.ipk`）。该 Makefile 使用外部预编译二进制，不在 SDK 内编译 Go 源码；流式 `apk` 打包使用 `build-apk.sh` 更直接。

### 4.2 OpenWrt 安装

在路由器 B 上以 root 运行（先解压并通过 scp 传到路由器临时目录）：

```sh
# 网关模式（推荐），显式指定 LAN 网桥和 LAN 网段
sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --name LAN-B-GW

# 多共享 LAN（最多 8 个、不重叠；也可用 --lan-cidrs 逗号分隔）
sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --lan-cidr 192.168.10.0/24 --name LAN-B-GW

# 同时启用可选 Web 控制台（仅 127.0.0.1:8787）
sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --name LAN-B-GW --web

# 网关不是 C 的默认网关时，才考虑显式源 NAT（见第 6.3 节）
sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --masquerade
```

`install.sh` 会在 OpenWrt 上同时写入 `/etc/config/gullix`（UCI）并与 `/etc/gullix/gateway.conf` 兼容；UCI 是 OpenWrt 侧配置源。更新安装读取现有 UCI（保留 `auto_route`/用户字段），也可在 LuCI “Gullix Gateway” 页面编辑后点击“Apply gateway rules”，或手工执行：

```sh
/usr/sbin/gullix-gateway-sync apply        # 读取 UCI -> gateway.conf/settings/nft/sysctl，reload fw4，必要时重启核心
/usr/sbin/gullix-gateway-sync --from-conf --no-restart  # Web 更新 gateway.conf 后同步 UCI/nft
```

UCI schema（`/etc/config/gullix`）：

```uci
config gateway 'gateway'
    option enabled '1'          # 0/1
    option lan_if 'br-lan'
    list shared_lan '192.168.2.0/24'
    list shared_lan '192.168.10.0/24'  # 最多 8 条
    option masquerade '0'
    option auto_route '1'
config service 'service'
    option prefix '/opt/gullix'
    option data_dir '/etc/gullix/data'
    option web_enabled '0'
    option web_listen '127.0.0.1:8787'
```

默认参数：`--prefix /opt/gullix`、`--data-dir /etc/gullix/data`、`--gullix-subnet 10.240.0.0/16`（核心从 `10.240.0.0/16` 中分配 `/24` 虚拟池）、`--lan-if br-lan`。安装脚本会：

1. 校验传入二进制为静态 ELF 且架构匹配；校验依赖 `/dev/net/tun`、`ip`（缺失时给出 opkg 安装提示并失败）；检查可选 CA 包（缺失只警告）。
2. 安装 `gullix-core`、`gullix-init` 及可选的 `gullix-web`/`gullix-tui` 到 `/opt/gullix`（原子替换，更新安装时先停止 procd 服务）。
3. 仅在 `/etc/gullix/data/config/core.ini` 不存在时运行 `gullix-init --dir /etc/gullix/data [--name NAME]` 初始化身份；**已有身份绝不覆盖**。
4. 写入 `/etc/gullix/gateway.conf` 与 `/etc/config/gullix`（UCI，保留已有用户设置；权限 644，不含任何密钥）。
5. 安装 `/usr/sbin/gullix-gateway-sync`、`/usr/lib/gullix/{gateway-common.sh,gullix-gateway.nft}`；安装 `/etc/init.d/gullix-core`（procd），启用并启动；指定 `--web` 时生成 600 权限的随机 Web 管理员口令文件（只打印路径，不回显口令）并安装/启用 `/etc/init.d/gullix-web`。
6. 指定 `--gateway` 时写入多网段 nft 集合与 `/etc/sysctl.d/99-gullix-gateway.conf`，立即开启 `net.ipv4.ip_forward=1` 并 reload fw4（备份/失败回滚见第 5 节）；`--no-gateway`/卸载清空共享 LAN 并移除规则（保留 `auto_route` 偏好与数据目录）。

安装完成后的激活流程（不在安装脚本内做，避免 Key 进入命令行历史/进程列表）：

```sh
# 使用自建 HTTPS 激活服务时先设置地址（不要写真实 Key 到文档/仓库）
export GULLIX_PORTAL_URL=https://active.lt12138.top
gullix-init --dir /etc/gullix/data --account activate
# 按提示从标准输入提供激活 Key；或使用 gullix-tui --data-dir /etc/gullix/data 在界面中操作
```

激活后在 TUI/Web 中与 A 建立信任/连接并确认双方开启 TUN。B 端许可 A 使用 TUN（跨 Key 必须显式授权）。

### 4.2.1 使用 opkg / apk 安装

- OpenWrt 24.10 及更早（opkg）：下载 `Gullix-Gateway-<ver>-openwrt-<arch>.ipk` 后执行 `opkg update && opkg install /tmp/Gullix-Gateway-<ver>-openwrt-<arch>.ipk`。
- OpenWrt 25.12+（apk）：下载同名 `.apk` 后执行 `apk update && apk add --allow-untrusted /tmp/Gullix-Gateway-<ver>-openwrt-<arch>.apk`（本地产物未签名；如使用自有签名请按固件信任链配置）。
- 安装包只安装二进制、procd 服务、UCI/LuCI 和同步助手，**不会初始化身份、激活账号或自动开启网关**；之后按第 4.2 节使用 `gullix-init` 和 UCI/LuCI 配置。

### 4.3 普通 Linux 网关

安装脚本通过 `/etc/openwrt_release` / procd 检测平台；普通 Linux 上运行相同命令时会检测到非 OpenWrt 并给出明确提示：

- 仍会安装二进制、初始化身份；procd 脚本只写入 `/etc/gullix/procd/` 作参考，**不会安装到 `/etc/init.d` 或自动启动服务**，请自行配置 systemd/其他服务管理。
- `--gateway` 时会生成独立表的 `/etc/nftables.d/gullix-gateway.nft` 与 `/etc/sysctl.d/99-gullix-gateway.conf`，但**不会自动执行 sysctl/nft 或修改现有防火墙**。手工应用：
  ```sh
  sysctl --system
  nft -f /etc/nftables.d/gullix-gateway.nft
  # 并自行确保开机重新加载（systemd unit / nftables.service / 发行版网络脚本）
  ```
- 卸载同样支持 `sh install.sh --uninstall [--purge-data]`（移除文件与服务脚本，不自动回退 `net.ipv4.ip_forward` 运行值）。
- 与 OpenWrt fw4 的差异：OpenWrt 的 `/etc/nftables.d/*.nft` 会被 fw4 自动 include 到 `table inet fw4` 中（文件内是链片段）；普通 Linux 生成的是带 `table inet gullix_gateway { ... }` 包装的独立表，需自行加载且不与其他防火墙框架自动整合。

## 5. 网关转发 / 防火墙 / MSS（OpenWrt fw4）

### 5.1 规则内容

`install.sh --gateway` 渲染 `gullix-gateway.nft` 到 `/etc/nftables.d/gullix-gateway.nft`，并在 `/etc/config/firewall` 中注册一个名为 `gullix_gateway` 的 `config include`（`type=script`，`path=/usr/share/gullix/gullix-gateway-fw4.sh`）。OpenWrt firewall4 的 ruleset 模板会在 `table inet fw4` 内执行 `include "/etc/nftables.d/*.nft"`，因此链片段自动加载；同时 fw4 会执行 include 脚本，在 fw4 自己的 `forward` 链顶部插入 `gx-* -> LAN` 精确 accept 规则。

真实 OpenWrt 上，nftables 同 hook 的多个 base chain 会继续按优先级执行：`priority filter -10` 的 `accept` 不能绕过 fw4 的 `forward`（其默认 policy 为 drop/末尾 reject）。因此 `gullix-gateway.nft` 负责 MSS clamping、共享 LAN accept 与 `iifname "gx-*" drop`；`gullix-gateway-fw4.sh` 的 fw4 include 规则负责让 fw4 的 `forward` 链真正放行 `gx-* -> LAN`，返回流量由 fw4 的 conntrack established/related 规则放行。该机制只改名为 `gullix_gateway` 的 firewall include 段，不影响其他 UCI 防火墙区域/规则。

渲染后的核心链（`gullix_gateway_forward`，IPv4）：

```nft
chain gullix_gateway_forward {
    type filter hook forward priority filter - 10; policy accept;
    meta nfproto ipv4 iifname "gx-*" oifname "br-lan" ip saddr 10.240.0.0/16 ip daddr { 192.168.2.0/24, 192.168.10.0/24 } tcp flags syn tcp option maxseg size set 1360
    meta nfproto ipv4 iifname "br-lan" oifname "gx-*" ip daddr 10.240.0.0/16 tcp flags syn tcp option maxseg size set 1360
    meta nfproto ipv4 iifname "gx-*" oifname "br-lan" ip saddr 10.240.0.0/16 ip daddr { 192.168.2.0/24, 192.168.10.0/24 } accept
    meta nfproto ipv4 iifname "br-lan" oifname "gx-*" ip daddr 10.240.0.0/16 ct state established,related accept
    iifname "gx-*" drop
}
```

说明：

- `gx-*` 匹配所有 Gullix TUN 接口（见 1.1 的 `gx-<12位hex>`），不依赖启动顺序或固定 hash 全名。
- 只允许 **Gullix 虚拟子网 → 配置的 LAN 网段** 的新流转发（`gullix → lan`）。
- LAN 回程仅允许 **已建立/相关** 流量（`ct state established,related`，`lan → gullix` 必要回程）。局域网主机主动发起进入 Gullix 的新连接默认不放行；这样的访问不是 Phase 1 目标。
- 规则只匹配配置的 `LAN_IF` 与共享 LAN 集合（`--lan-if` / 重复 `--lan-cidr` 或 `--lan-cidrs`；最多 8 个不重叠网段）；`--gateway` 必须显式给出至少一个网段，不会默认放行全部私网。
- **最后的 `iifname "gx-*" drop`** 拒绝所有其他从 Gullix TUN 进入的转发流量，包括 WAN 出站和未配置的其他接口，防止把网关误变成出口节点/路由器。
- **TCP MSS clamping**：TUN MTU 为 1400，规则对 `gx ↔ LAN` 的 TCP SYN/SYN-ACK 将 MSS 设为 1360（1400 - 20 IP - 20 TCP，等效于 `set rt mtu` 在 TUN MTU 1400 下的结果），避免大包因隧道 MTU 卡住。若你修改核心 TUN MTU，需要同步调整模板里的 1360。
- `gullix-gateway.nft` 位于 `priority filter - 10`，负责 MSS clamping、共享 LAN 转发和最后的 `gx-*` drop；仅它的 accept 不会阻止后续 fw4 `forward` base chain，因此另由 `gullix-gateway-fw4.sh` 在 fw4 `forward` 链插入精确 accept。不匹配 `gx-*` 的其他流量继续交给 fw4 原有规则处理。
- **默认不做 WAN 出站 NAT / 默认路由**：没有 `masquerade` 链（除非 `--masquerade`），没有修改默认路由，也不会给 LAN 主机发放 Gullix 虚拟 IP。

### 5.2 IPv4 forwarding 持久化

写入 `/etc/sysctl.d/99-gullix-gateway.conf`：

```conf
# Managed by Gullix OpenWrt gateway installer.
net.ipv4.ip_forward=1
```

OpenWrt 安装时立即 `sysctl -w net.ipv4.ip_forward=1`；重启后由系统 sysctl 初始化读取 `/etc/sysctl.d/` 持久化。卸载不会自动把运行中的 `net.ipv4.ip_forward` 改回 0（可能影响其他服务），只移除本包文件。

### 5.3 备份 / 失败回滚 / 更新

- 每次启用/更新网关规则前，创建 `/etc/gullix/backup-p4-<时间戳>/`（700），备份已存在的 `gullix-gateway.nft`、`99-gullix-gateway.conf` 以及副本 `firewall.config`（`/etc/config/firewall`）。安装会新增/更新仅名为 `gullix_gateway` 的 include 段；失败回滚会恢复 `firewall.config`（若存在）或删除该 include 段。
- 新规则先渲染到临时文件并用 `nft -c -f` 做语法校验（fw4 片段会包在临时 `table inet fw4_probe` 中校验），失败则中止。
- OpenWrt 写入后立即执行 `sysctl -w net.ipv4.ip_forward=1` 与 `fw4 reload`（或 `/etc/init.d/firewall reload`）。任一步失败会恢复旧文件/删除新文件并记录原 `ip_forward` 值回滚，再 reload fw4，然后以错误退出。
- 更新安装：重新运行相同 `install.sh` 命令（或直接运行新包内脚本）；脚本读取 `/etc/gullix/gateway.conf` 保留已有路径和网关参数，停止 procd 服务、原子替换二进制、保留已有身份与 Web 口令文件、更新 nft/sysctl 并 reload、重新启动服务。
- `--no-gateway` 更新会移除本包 nft/sysctl 文件、删除 `gullix_gateway` firewall include 段并 reload fw4（不删除备份）。

## 6. 客户端 A 侧静态路由（Phase 1 手工）

A 只需把 B 的 LAN 网段路由到 **B 的 Gullix 虚拟 IP**经 A 侧 Gullix TUN 发出。核心虚拟池从 `10.240.0.0/16` 中分配 `/24`，由核心按对端公钥顺序决定哪一侧发起 `tryAutoTun` 并获得 `.1`（分配方），另一侧为 `.2`；**因此网关 B 可能是 `.1` 也可能是 `.2`，不要硬编码**。务必在 B 上执行 `ip -4 addr show dev gx-*`（或查看客户端/Web 界面）取得 B 实际的 TUN 虚拟 IP，再填入下面的 `--gateway-ip` / Windows 路由命令。

> 本目录测试中实际出现过两种顺序（A=`.1`/B=`.2` 与 B=`.1`/A=`.2`），两种情况下只要 A 的路由指向 B 的实际 TUN IP，转发都正常。

### 6.1 Windows 客户端 A

管理员 PowerShell / CMD：

```powershell
# 查看现有路由（确认 A 的 TUN 适配器及虚拟网段已经存在）
route print
Get-NetRoute -DestinationPrefix "10.240.*"

# 方式 1：持久路由（-p 写入注册表；10.240.0.1 替换为 B 的虚拟 IP）
route add 192.168.2.0 mask 255.255.255.0 <B_TUN_IP> -p

# 方式 2：PowerShell 新建路由（接口选择 Gullix TUN 适配器，NextHop 为 B 虚拟 IP）
# 先用 Get-NetAdapter / Get-NetRoute 找到 Gullix TUN 对应的 InterfaceIndex
New-NetRoute -DestinationPrefix "192.168.2.0/24" -InterfaceIndex <GullixTUN接口索引> -NextHop <B_TUN_IP> -RouteMetric 5

# 查看 / 删除
route print 192.168.2.0
route delete 192.168.2.0 mask 255.255.255.0
Remove-NetRoute -DestinationPrefix "192.168.2.0/24" -Confirm:$false
```

注意：

- 持久路由（`-p` 或 `New-NetRoute`）在重启后仍在；若 B 的虚拟 IP 变化（重新组网/分配了不同的 `/24` 池），需删除旧路由并用新虚拟 IP 重新添加。**TUN 接口重建后接口索引/名称也可能变化**，使用 `New-NetRoute` 绑定接口索引时需相应更新。
- 若 Windows 有多个虚拟网卡/默认路由，建议指定接口（`New-NetRoute -InterfaceIndex` 或 `route add ... if <ifindex>`），避免选错下一跳路径。
- 当前 Windows 客户端核心是否提供专用路由界面不在 Phase 1 范围；上述为系统标准路由命令，不修改 Gullix 客户端/安装包。

### 6.2 Linux 客户端 A

> **Phase 2 起默认自动路由**：当网关 B 配置了共享 LAN 网段且 A 已授权（同账号默认允许；跨账号需 `lan.route`），核心会自动添加/清理路由，通常无需运行本节的命令。自动路由总开关可在 Web/Windows 设置中关闭；手动方式继续保留，但自动路由开启时不要添加与已安装自动路由冲突/重复的静态路由（核心遇到本机已有路由会标记冲突并拒绝覆盖）。

使用本目录的 `client-route.sh`（需 root 执行 add/del；自动选择唯一的 `gx-*` TUN 接口，也可显式 `--tun-if`）：

```sh
# 添加：LAN 192.168.2.0/24 经网关 B 的实际 TUN 虚拟 IP (<B_TUN_IP>) 走 Gullix TUN
sh client-route.sh add --lan-cidr 192.168.2.0/24 --gateway-ip <B_TUN_IP>

# 指定接口 / 覆盖冲突的精确路由
sh client-route.sh add --lan-cidr 192.168.2.0/24 --gateway-ip <B_TUN_IP> --tun-if gx-0123456789ab --force

# 查看 / 删除
sh client-route.sh show --lan-cidr 192.168.2.0/24
sh client-route.sh del --lan-cidr 192.168.2.0/24 --gateway-ip <B_TUN_IP>
```

等价的手工命令：

```sh
ip route add 192.168.2.0/24 via <B_TUN_IP> dev gx-<12位hex>
ip route show 192.168.2.0/24
ip route del 192.168.2.0/24 via <B_TUN_IP> dev gx-<12位hex>
```

注意：

- 该路由不会持久化到重启；TUN 接口销毁时内核通常会自动移除相关路由。TUN/虚拟 IP 重建后重新执行 `add`。
- `client-route.sh` 的 `add` 在完全相同的路由已存在时返回 0（幂等）；存在不同精确路由时默认拒绝并提示，使用 `--force` 才替换；`del` 对不存在的路由返回 0；`show` 无路由时退出非零。
- `--gateway-ip` 应是 B 在 Gullix TUN 中的虚拟 IP，不是 LAN 网关的 `192.168.2.1`。

### 6.3 C 的回程路径与 `--masquerade`

- **B 是 C 的默认网关（最常见）**：C 回包发给 B；B 的内核已有 Gullix 虚拟网段路由（核心自动添加 `10.240.x.0/24 dev gx-*`），直接按原源 IP 转发回 A，无需 NAT。C 能看到 A 的虚拟源 IP。
- **B 不是 C 的默认网关**：C 会把回包发给原默认路由器，可能无法回到 B/A。两种解决方式：
  1. 在 C（或原默认路由器）上添加到 Gullix 虚拟网段（如 `10.240.0.0/16`，至少 B 分配给 A 的 `/24`）经 B 的 LAN IP 的静态路由；或者
  2. 在网关 B 上显式启用 `--masquerade`（`install.sh --gateway ... --masquerade`），添加可选的 `gullix_gateway_srcnat` 链，仅对 `oifname LAN_IF`、`ip saddr GULLIX_SUBNET`、`ip daddr LAN_CIDR` 做源 NAT。C 看到的是 B 的 LAN 地址，回包回到 B 后再由 conntrack 还原给 A。
- `--masquerade` **默认关闭**。它会隐藏 A 的真实虚拟源 IP、削弱端到端可观测性与基于源 IP 的 LAN 访问控制；只在非默认网关等确实需要时开启，并确认 LAN 侧安全影响。

### 6.4 客户端侧安全检查清单

- [ ] A 与 B 已连接且互相信任（好友/信任请求已接受，权限正确）。
- [ ] A 与 B 两端均开启 TUN；B 的界面显示已为本对端创建 `gx-*` 接口与虚拟 IP。
- [ ] 跨 Key 对端已在 B 的“设备权限”中允许 TUN（同 Key 默认允许，除非被显式拒绝）。
- [ ] B 已运行 `install.sh --gateway --lan-if ... --lan-cidr ...`；`sysctl net.ipv4.ip_forward` 为 1；`nft list chain inet fw4 gullix_gateway_forward` 存在。
- [ ] A 已添加指向 B 局域网网段的静态路由，且经 B 虚拟 IP 走 `gx-*`。
- [ ] C 防火墙允许来自 Gullix 虚拟子网的相应 ICMP/TCP/UDP 入站；C 默认网关为 B（或已配置回程路由/NAT）。
- [ ] 未在 A 上把整个互联网流量（0.0.0.0/0）路由进 B；本网关仅转发配置的 LAN 网段。

## 7. OpenWrt 验证步骤与排错

在真实 OpenWrt 路由器上安装后：

```sh
# 服务/进程（核心为独立进程，不应带 --managed）
/etc/init.d/gullix-core status
ps w | grep gullix-core
/etc/init.d/gullix-web status      # 仅 --web 时

# TUN 与路由（对端连接并开启 TUN 后）
ip -brief link | grep '^gx-'
ip -4 addr show dev gx-<12位hex>
ip route show | grep '10.240'
cat /proc/sys/net/ipv4/ip_forward

# fw4 规则包含与链内容
fw4 check
nft list chain inet fw4 gullix_gateway_forward
nft list chain inet fw4 forward | grep "gullix-gateway"   # fw4 include 插入的精确 accept
nft list chain inet fw4 gullix_gateway_srcnat   # 仅 --masquerade

# 日志
logread -e gullix-core
ls -l /etc/gullix/data/logs/
```

```sh
# 从客户端 A（Windows CMD / Linux）验证
ping 192.168.2.10
# Linux: 用大型 TCP 传输验证 MSS/转发不卡顿；可用 ss -ti 或抓包查看 MSS <= 1360
nc -vz 192.168.2.10 22
```

预期：A 能 ping 通 C；A 到 C 的 SYN/SYN-ACK MSS 被压到 1360；C 回包经 B 转发回 A；`gx-*` 发往 WAN 或其他非配置 LAN 的转发被丢弃。若异常按以下排查：

| 现象 | 排查 |
| --- | --- |
| 核心无法创建 TUN | `ls -l /dev/net/tun`；安装 `kmod-tun`；`ip` 是否存在（`ip-full`）；日志 `logread -e gullix-core` |
| 没有 `gx-*` 接口 | TUN 未启用、对端未在线/未授权 TUN、未建立连接；在 TUI/Web 确认双方 TUN 与权限（跨 Key 需显式允许 `tun.join`） |
| A ping 不通 C | A 是否加静态路由；B 是否 `ip_forward=1`；`nft list chain inet fw4 gullix_gateway_forward` 是否有包计数；`--lan-if`/`--lan-cidr` 是否与 B 实际 LAN 一致；C 防火墙是否放行 |
| 小包通、大包/TCP 卡住 | 确认 MSS 规则存在且为 1360；TUN MTU 应为 1400；检查中间网络 MTU；抓包确认 SYN MSS |
| C 收不到回包/回包丢 | C 默认网关是否为 B；不是则配置 C 的回程路由或显式 `--masquerade` |
| 无法访问网站/其他网段 | 设计如此：默认不转发 WAN、不提供出口节点；只配置的 LAN 网段可达 |
| 重启后规则不在 | 确认 fw4 正常启动且 `/etc/nftables.d/gullix-gateway.nft` 存在；`fw4 reload` 后检查；sysctl 文件在 `/etc/sysctl.d/` |
| TUN 重建后客户端路由失效 | 重新执行 `client-route.sh add` 或 Windows `route add`；不要依赖旧接口索引 |
| 更新后旧 Web 服务残留 | 用 `--no-web` 重跑 `install.sh` 或手工停止并 `/etc/init.d/gullix-web disable` |

### 7.1 未在真实 OpenWrt 硬件上实测的说明

本轮验证在 BHF-b（Ubuntu 22.04）上使用隔离 network namespace + veth/bridge + 真实 `gullix-core-linux`/TUN + nftables 完成（见第 10 节）；**没有真实 OpenWrt 设备/路由器**，因此：

- procd 脚本已做 `sh -n` 与结构检查、安装脚本在 staging root（模拟 OpenWrt）下验证文件生成/权限/身份保留/更新/卸载；实际 `/etc/init.d/gullix-core enable/start/restart`、`rc_procd`、`logread` 行为需在真实 OpenWrt 上确认。
- fw4 的 `/etc/nftables.d/*.nft` 自动 include 机制来自 OpenWrt firewall4 上游模板（已验证），但未在真实 fw4 路由器上执行 `fw4 reload`；实际固件若使用旧版 fw3/iptables 不兼容（安装脚本会明确报错）。
- OpenWrt 的 BusyBox 版本差异（`od`/`dd`/`awk`）建议首次安装时检查脚本输出；安装脚本按 POSIX sh/BusyBox 语法编写。

## 8. 卸载与清理

```sh
# 卸载：停止/禁用并删除 procd 服务，移除 nft/sysctl 规则并 reload fw4，
# 删除 /opt/gullix 下的本包二进制、/etc/gullix/gateway.conf 与 /etc/config/gullix；
# 保留 /etc/gullix/data、Web 口令、日志与备份目录
sh install.sh --uninstall

# 明确同时删除数据目录（身份/口令/日志）：
sh install.sh --uninstall --purge-data
```

- 卸载会移除本包的 `/etc/nftables.d/gullix-gateway.nft`、`/etc/sysctl.d/99-gullix-gateway.conf`、`/usr/share/gullix/gullix-gateway-fw4.sh`，并删除仅由本包创建的 `gullix_gateway` firewall include 段，OpenWrt 上执行 `fw4 reload`；不删除用户其他防火墙配置。
- 不会自动把 `net.ipv4.ip_forward` 运行值恢复为 0。
- 备份目录 `/etc/gullix/backup-p4-*` 保留供审计/回滚，不自动删除。
- 普通 Linux 上同样可用 `--uninstall` 移除本包文件/服务脚本；请自行清理其他服务管理器的引用与手工加载的 nft 表（如已加载，可执行 `nft delete table inet gullix_gateway`）。

## 9. 安全边界与 root 风险

- 仅转发配置的 LAN 网段；默认不转发 WAN、不做 NAT、不分配默认路由，不改变网络出口。
- 防火墙仅匹配 `gx-*` 接口和配置的 LAN 接口/网段；其他 TUN（`tun0` 等）不会被匹配。只有已连接且已获授权 TUN 的对端流量能进入 Gullix TUN。
- 跨 Key 好友/手动信任默认不允许 TUN，必须显式授权；请只对可信设备开放 TUN 与 LAN。
- 网关核心以 root 运行（TUN/路由/转发需要）：授予网关 root 等价于授予该主机网络控制能力；请保护 SSH/Web/激活凭据，保持系统更新。
- Web 控制台仅绑定 `127.0.0.1:8787`，管理员口令文件模式 600 且安装脚本不回显；不要将 Web 直接暴露到公网。使用回环监听时可通过 SSH 隧道访问。
- 不在文档、仓库或命令行历史中保存真实激活 Key、token、口令；`--masquerade` 会隐藏客户端源地址，请评估 LAN 侧访问控制影响。

## 10. Phase 1 / Phase 2 验证记录（BHF-b 隔离环境）

在 BHF-b（Ubuntu 22.04，root，内核支持 network namespace/veth/tun/nftables）上使用隔离 network namespace 验证，不触碰生产的 8788/9000/5502/5504 服务、生产 state、Nginx、灯塔或 BHF-b 主机网络。具体结果见 `docs/END_TO_END_VERIFICATION.md` 的 P4/P5 章节。Phase 1 简要：

- 实际核心 TUN 在隔离命名空间中创建为 `gx-<12位hex>`（最终轮 A/B 例：`gx-bf19979e9bb1` / `gx-7462787aaeb1`），IP 分配角色按公钥顺序决定（实测出现 A=.1/B=.2 与 B=.1/A=.2 两种顺序），防火墙 `gx-*` 通配匹配正常。
- 在 A/B/C 隔离拓扑中实测：A 经 B 的 Gullix TUN 转发 ping C（3/3，0% 丢包）；TCP 下载 512 KiB 成功；C 收到的 SYN MSS 为 1360，C 发出的 SYN-ACK MSS 为 1460，经 B 转发后 A 收到的 SYN-ACK 为 1360、B 出向 SYN-ACK 为 1360（双向 MSS clamping 生效）；C 看到的源 IP 为 A 的 TUN IP（无 NAT）；到 B 的 WAN 侧目标 198.51.100.1 的 ping 100% 丢包（`gx-*` 转发丢弃生效），且路由清理正常；停止/重启 Web A 不影响核心与转发；将 B 的 TUN 重命名为另一个 `gx-*` 名称后转发仍正常；TUN 关闭后双方 `gx-*` 接口、核心虚拟网段路由及 A 客户端路由均自动消失，nft 规则保留；TUN 重建后重新添加 A 路由即可恢复转发；**停止并重启 B 核心、重连后 TUN 重建、静态 nft 规则仍生效且 A 可重新访问 C**；核心停止后接口与核心路由清理；隔离测试期间 BHF-b 主机 `/etc/hosts` 未变，命名空间/进程/临时目录全部清理。
- 生产服务未重启/未修改，测试资源全部清理。

**Phase 2 实测（见 P5 章节）**：网关通过 Web API 设置共享网段后，已连接 TUN 的客户端 A 自动安装 `192.168.2.0/24 via <B_TUN_IP> dev gx-*`（无需手工路由）并 ping/TCP 访问 C；跨账号设备未授权时仅记录 denied 且 ping 失败；授权后立即安装、撤销后立即删除；自动路由总开关关闭/开启可清理/恢复；与已有系统路由冲突时报告 conflict 且不覆盖；共享网段含默认路由/TUN 网段时 Web 返回 400；网关移除配置、关闭 TUN、对端断开后 A 路由自动清理，恢复后自动重建；A 出现默认路由或访问 WAN 侧目标均被拒绝；核心停止后自动路由与 TUN 清理；安装脚本 staging 验证 `gateway-settings.json` 同步（`--lan-cidr` 更新、保留 auto_route、`--no-gateway`/`--uninstall` 清空共享网段）。

## 11. Phase 2 自动子网路由（已实现）

### 11.1 网关共享 LAN 网段与 config

- 核心配置文件：`<data-dir>/config/gateway-settings.json`，字段 `shared_lans`（最多 8 个规范化 IPv4 CIDR）与 `auto_route`（客户端自动路由总开关，默认 `true`；旧/安装脚本文件缺少该字段时默认 true）。
- `install.sh --gateway --lan-cidr X` 安装/更新时同步写入核心配置（保留已有 `auto_route` 偏好）；`--no-gateway`/`--uninstall` 清空共享网段（保留 `auto_route`，除非 `--purge-data` 删除数据目录）。
- 校验：拒绝 `0.0.0.0/0`、`0.0.0.0/8`、回环 `127/8`、链路本地 `169.254/16`、组播 `224/4`、保留 `240/4`、Gullix TUN 网段 `10.240.0.0/16` 及其重叠网段、重复/互相重叠网段、超过 8 条；CIDR 规范化（主机位去除）。
- 只能通过已认证、已信任、在线且双方 TUN 已建立的连接通告给已获授权 `tun.join` 的对端。OpenWrt 防火墙（Phase 1 nft）仍只放行安装脚本配置的单一 `LAN_CIDR` 与 `br-lan`；核心允许最多 8 条用于通用/Linux 多网段场景，OpenWrt 上新增网段必须同步运行 `install.sh --gateway --lan-cidr` 更新 nft。Web 设置在 `/etc/gullix/gateway.conf` 存在且仅一个共享网段时会尽力同步 `LAN_CIDR`，但不会直接修改/重载 nft；多个网段时给出警告。

### 11.2 通告协议与旧版本兼容

- 复用现有已认证节点控制流 gRPC，新增 JSON 控制消息类型 `AdvertiseRoutes` 与 `RequestRoutes`；载荷为 `{version, gateway_ip, shared_lans}`。不使用未认证数据面。
- 仅当本地 TUN 开启且该对端 TUN 已激活时发送通告；TUN 建立后双方会发送自己的通告并请求对端通告（避免时序竞态）。关闭 TUN、清空共享网段、撤销权限或对端离线时发送空通告撤回/清理；对端断开时本端直接清理。
- 旧版本对端不识别新消息类型会返回失败而不影响连接；新版本忽略该错误并继续正常运行（旧版本不会收到自动路由，仍可手工路由，Phase 1 兼容）。

### 11.3 客户端自动路由策略与清理

- **同激活 Key 设备**：默认允许对端共享的每个 LAN 网段（需 `tun.join` 未被拒绝；可在设备权限中逐网段关闭）。
- **跨 Key / 手动信任设备**：默认拒绝；必须在设备权限中对该对端逐网段允许 `lan.route`（且必须允许 `tun.join`）。
- **总开关**：`gateway-settings.json` 的 `auto_route` 默认开启；关闭后不自动安装路由并清理已安装的自动路由，手动路由（`client-route.sh`/Windows 路由命令）仍可使用。重新开启会按已通告网段重新安装。
- **权限存储**：`config/peer-permissions.json` 扩展 `allow_lan_routes`（跨 Key 显式允许）与 `deny_lan_routes`（同账号逐网段拒绝）；旧权限文件无这两个字段仍兼容。gRPC `SetPeerPermission` 复用 `Capability="lan.route", Network=<CIDR>`（`Remove=true` 撤销/拒绝，`Remove=false` 允许）；`GetPeerPermissions` 返回 `routes`（网段、是否授权、是否已安装、状态、详情）、`accountPeer` 及 `lan.route` grants。
- **安装/清理**：
  - Linux：`ip -4 route add <CIDR> via <对端TUN虚拟IP> dev gx-*` / `del`；不依赖固定接口名，且使用实际对端 TUN IP（`.1`/`.2` 角色不固定）。
  - Windows：`netsh interface ipv4 add/delete route <CIDR> <TUN接口名> 0.0.0.0 metric=5 store=active`（非持久 active store，接口/核心清理时移除；命令生成由 Go 单测覆盖）。本轮环境非管理员，未执行真实 Windows TUN/路由冒烟，保留人工验证步骤。
  - 核心记录每条路由归属（peer pubkey + CIDR + interface/gateway），只删除自己安装的路由；不删除任何外部路由。
- **清理条件**：对端离线/断开、TUN 关闭、权限撤销、解除信任/准入、核心停止、网关撤回通告（配置移除/清空）、网段无效、自动路由总开关关闭，均会移除对应路由。重新连接/恢复权限/重新通告/TUN 重建后自动重新评估安装。
- **冲突与安全**：当广告 CIDR 与本机接口网段、系统现有路由（排除默认路由和自身已管理路由）、其他对端已安装路由重叠，或网段本身是保留/默认/TUN 网段时，拒绝安装并在状态/UI 报告 conflict/error，不覆盖现有路由；重复通告与重连幂等。不安装默认路由、不做 DNS/DHCP、不引入 WAN 出口。

### 11.4 Linux Web 与 Windows Flutter 入口

- **Linux `gullix-web`**：
  - 设置页新增“局域网网关与自动路由”面板：自动路由总开关、网关共享 LAN CIDR 列表（添加/移除/保存）、对端共享路由状态表（对端、网段、状态/冲突详情、网关虚拟 IP、接口）与“刷新并重新通告”按钮。相关 API：`GET /api/routes`、`POST /api/routes/settings`。
  - 设备权限弹窗新增“对端共享局域网路由”列表：显示当前通告 CIDR/状态/授权开关；同账号默认开、跨账号默认关，可逐网段切换（内部调用现有权限接口，`capability=lan.route`）。
- **Windows Flutter 客户端**：
  - 设置页新增“自动添加对端局域网路由”总开关与已安装/冲突/失败状态/错误提示；
  - 设备权限弹窗新增“对端共享局域网路由”逐网段允许开关（同账号默认开、跨账号默认关）与状态文案（中英文齐全）。
- 旧版核心未实现新 gRPC 方法时，新客户端会返回明确错误，不崩溃；核心与客户端需配套更新。

### 11.5 Phase 2 验证与限制

- Go 单测覆盖：网段规范化/拒绝非法与保留网段/上限/重叠；同账号默认允许与逐网段拒绝；跨账号默认拒绝、授予、撤销、`tun.join` 必需；通告解析过滤无效网段；安装/幂等/更新/清理；自动路由总开关；冲突（接口/系统路由/其他对端）；对端离线/TUN 关闭/核心停止清理且不误删外部路由；Linux/Windows 路由命令生成与 `route print`/`ip route` 解析；Web API 校验与 `gateway.conf` 同步。
- BHF-b 真实隔离 netns 验证（P5）：见 `docs/END_TO_END_VERIFICATION.md` 第 10 节（自动路由成功、跨账号未授权拒绝、授权/撤销、冲突、非法 CIDR、配置移除/恢复、TUN 关闭/恢复、断开/重连清理与恢复、无默认路由/WAN 不可达）。
- **未实测边界**：真实 OpenWrt 硬件（真实固件 procd/fw4、LuCI 页面实际渲染/提交）、真实 Windows 非管理员环境无法执行 Wintun/路由冒烟（实际 Windows 路由与 TUN 联动待管理员手工验证）、真实 Windows↔OpenWrt 双机全流程、macOS。
- **P6 更新（本轮）**：OpenWrt 多共享 LAN（最多 8 条）写入 UCI/gateway-settings/nft；`gullix-gateway-sync` 与 LuCI 配置页；opkg `.ipk` 构建路径与 Makefile 模板；TUI 专用“路由”页（TUN/共享 LAN/每对端路由状态、自动路由开关、`:routes` 命令）；Web 多网段 gateway.conf 同步与同步助手调用；详见第 13 节。
- **仍未实现**：真实 OpenWrt/LuCI 硬件实测、真实 opkg 安装（本机无 opkg/OpenWrt SDK 环境）、Windows 真机路由冒烟、出口节点/全流量 WAN、DNS/DHCP 产品化、macOS。

## 12. 后续未实现项

- 出口节点/全流量模式（把整机流量经网关出 WAN）、NAT 产品化配置；DNS/DHCP 转发。
- 真实 OpenWrt 硬件、真实 Windows↔OpenWrt 双机手工验收。
- 自动子网发现（无需网关显式配置的网段发现）与更细粒度主机的客户端侧访问策略。
- macOS 支持。

## 13. P6：OpenWrt 产品化收尾

- **多共享 LAN**：`--lan-cidr` 可重复，或 `--lan-cidrs a,b`；UCI `list shared_lan` 最多 8 条，核心 `gateway-settings.json` 与 nft 集合一致。`--no-gateway`/`--uninstall` 清空 `shared_lans` 并保留 `auto_route`。校验与核心一致（IPv4、保留/TUN 10.240.0.0/16 重叠、重复/互相重叠、超 8 条、默认路由拒绝）。
- **UCI/LuCI**：`/etc/config/gullix` 为 OpenWrt 侧源配置；`gullix-gateway-sync` 在 procd 核心启动前同步，手工/LuCI 修改后可执行 `apply`；Web 保存路由设置后调用 `--from-conf --no-restart` 并返回同步警告。LuCI 文件位于 `luci/`，需要 `luci-base`/rpcd UCI ACL；因无真实 OpenWrt 环境，本轮仅做 JS/JSON 语法与静态路径检查，需在真实 LuCI 上复验。
- **opkg/ipk**：`build-ipk.sh` 产出 OpenWrt gzip 压缩 tar `.ipk`（`debian-binary`、`control.tar.gz`、`data.tar.gz`；真实 OpenWrt opkg 不接受 Debian ar 格式），`control` 含 kmod-tun/ip-full/ca-bundle/firewall4/luci-base 依赖与架构映射，`conffiles=/etc/config/gullix`，`postinst` 不自动创建身份/不激活账号，`prerm` 停止/禁用服务并移除规则。`Makefile` 为 OpenWrt SDK 模板；无真实 opkg 安装测试。
- **TUI**：新增第 8 页“路由/Routes”与 `:routes` 命令：TUN 状态/接口/IP、auto_route、共享 LAN、每对端路由（授权/安装/状态/错误/更新时间）及自动路由开关（保留 shared_lans）；老核心不支持 RPC 时显示明确提示。TUI 单测覆盖行/详情/空状态/不可用回退。
- **验证**：`test.sh` 覆盖多 LAN staging 安装、重叠拒绝、UCI auto_route 保留、`--from-conf` 同步、nft 语法、no-gateway、ipk 归档、卸载数据保留、LuCI JS/JSON；BHF-b netns 多 LAN 真实验证（两条自动路由/两 LAN 主机可达/移除一条只清对应路由/剩余可达/无默认路由/WAN 不可达）见 `docs/END_TO_END_VERIFICATION.md` 第 11 节。
