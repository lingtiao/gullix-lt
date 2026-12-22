<div align="center">

<img src="icon.png" alt="Gullix" width="96">

# Gullix

**面向个人设备互联、服务共享与私有网络探索的 P2P 网络系统。**

**简体中文** · [English](README_en.md)

[![官网](https://img.shields.io/badge/website-2t2t.top-1F6FEB?style=flat-square&logo=googlechrome&logoColor=white)](https://2t2t.top)
![Version](https://img.shields.io/badge/version-26.1-2563EB?style=flat-square)
![License](https://img.shields.io/badge/license-AGPL--3.0-3DA639?style=flat-square)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20Android-4B5563?style=flat-square)
![Go](https://img.shields.io/badge/Go-1.27-00ADD8?style=flat-square&logo=go&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-3.47.6-02569B?style=flat-square&logo=flutter&logoColor=white)

[官网](https://2t2t.top) · [主要功能](#主要功能) · [界面一览](#界面一览) · [终端工作台](#终端工作台) · [下载](#下载) · [快速开始](#快速开始) · [系统架构](#系统架构) · [从源码构建](#从源码构建) · [更新日志](CHANGELOG.md)

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.png">
    <img alt="Gullix 桌面客户端总览" src="docs/images/hero-light.png" width="92%">
  </picture>
</p>

Gullix 为每台设备生成独立身份，在双方授权后建立节点连接，并把本机 TCP/UDP 服务开放给可信设备。灯塔协助发现和打洞。设备可通过 QUIC 直连，也可在双方都接入同一座支持中继的灯塔时由该灯塔转发流量。

网络核心源自 **[X140J/Gullix-core](https://github.com/X140J/Gullix-core)**，本仓库在其基础上继续演进。Gullix 提供 Flutter 图形客户端和终端工作台（TUI），两者都通过本机控制接口操作 Go 网络核心。

本仓库包含客户端与网络核心的源码、协议、测试与构建工具。账号激活与官网门户（[2t2t.top](https://2t2t.top)）属于独立部署的服务，源码不在本仓库内。

## 主要功能

- **一套客户端，四个平台**：Windows amd64/arm64、Linux amd64/arm64、macOS 13+ Universal，以及 Android arm64-v8a/x86_64。
- **设备身份自持**：Ed25519 密钥在本机生成，节点以设备公钥识别，私钥不出本机。
- **双方授权的直连**：可达地址直连或经灯塔按公钥发现，双方白名单互信后才建立 QUIC 链路。
- **服务共享**：把本机 TCP/UDP 服务发布给可信设备，或将远端服务映射到本机 IPv4 / IPv6 地址，默认监听回环地址。
- **灯塔发现**：固定公钥校验、候选池探测，按成功率与延迟波动评分并自动切换发现服务。
- **虚拟组网**：双方启用 TUN 后协商虚拟 IPv4，跨网络访问对端设备。
- **Windows TUN 直连服务**：Windows 图形客户端与核心在开启 TUN 后自动维护仅允许 Gullix 虚拟网段（`10.240.0.0/16`）入站的防火墙规则，并在设置页提供 TUN 直连诊断（入站阻止规则冲突、仅回环监听服务提示）；禁用冲突的用户阻止规则需逐条勾选并确认。详见 [Windows TUN 直连服务](docs/WINDOWS_TUN_DIRECT.md)。
- **家庭内网 VPN**：在图形客户端的「设置 → 家庭内网 VPN」中，家中设备可选择要共享的直连私有 IPv4 网段，并逐台授权。远程设备选择要接入的网段后，即可通过原有内网 IP 使用 TCP、UDP 服务。双方都需启用 TUN。
- **终端工作台**：在 Windows、Linux、全志 V3s 或 Docker 中通过键盘管理节点，可连接由 systemd 等服务管理器常驻运行的核心。
- **开源**：AGPL-3.0，附带架构文档、测试与多平台发布流程。

## 界面一览

<p align="center">
  <img src="docs/images/tour-zh.png" alt="Gullix 的设备、服务与设置页面" width="92%">
</p>

界面支持浅色、深色与跟随系统主题，并随窗口宽度在桌面侧栏与窄屏图标栏之间自适应，界面语言可切换简体中文与 English。上方的桌面界面截图取自客户端的浏览器演示模式，使用内存示例数据。

### Android 客户端

<p align="center">
  <img src="docs/images/android-overview.jpg" alt="Gullix Android 客户端总览，展示核心运行状态和网络概况" width="280">
</p>

## 终端工作台

<p align="center">
  <img src="docs/images/tui-overview.png" alt="Gullix 终端工作台总览，展示核心状态、实时流量和网络诊断" width="92%">
</p>

在终端查看实时流量与连接拓扑、审批接入请求、管理设备信任，或发布和映射 TCP/UDP 服务。按 `1`–`7` 切换总览、设备、服务、拓扑、审批、活动和设置，按 `:` 打开命令面板，按 `?` 查看快捷键。可用 `:language zh-CN` 和 `:language en` 切换界面语言。

**Windows** 安装与架构匹配的 TUI 安装包后，从开始菜单打开 **Gullix TUI**。首次进入总览时按 `a` 创建设备身份，再按 `a` 启动核心。已有身份可用 `gullix-tui.exe --data-dir "C:\path\to\Gullix"` 打开。

**Linux** 解压与架构匹配的节点包，在解压目录执行以下命令，然后在 TUI 中输入 `:start` 启动核心。

~~~sh
sh install.sh --name MyNode
"$HOME/.local/bin/gullix-tui"
~~~

需要常驻时，在 systemd 用户会话中执行 `sh install.sh --service --name MyNode`，再打开 TUI。按 `q` 退出时，TUI 会停止由它启动的核心。由 systemd 等服务管理器启动的核心继续运行。可用 `gullix-tui --data-dir DIR --status` 获取核心状态的 JSON 输出。

安装包见[下载](#下载)。编译打包、完整按键表和 V3s Buildroot 安装见[终端工作台指南](gullix-source/Gullix-core-main/deploy/node/README.md)，容器和数据卷配置见 [Docker TUI 指南](gullix-source/Gullix-core-main/deploy/node/DOCKER.md)。

## 下载

从[官网下载页](https://2t2t.top/download.html)获取 Gullix，页面会根据设备显示对应平台的下载包、校验值和安装说明。也可前往 [GitHub Releases](https://github.com/Gullord/Gullix/releases/latest) 查看最新版本和更新记录。

| 平台 | 下载包 | 说明 |
| --- | --- | --- |
| Windows 10 及以上 | 图形客户端安装程序或便携 ZIP（amd64 / arm64）；TUI 安装程序（amd64 / arm64） | Snapdragon 等 ARM 设备选择 arm64；TUI 节点包为 0.7.5 系列。 |
| macOS 13 及以上 | Universal DMG | 支持 Apple Silicon 和 Intel，首次启动说明见下方发布指南。 |
| Linux | 图形客户端 tar.gz、deb、rpm、pkg.tar.zst（amd64 / arm64）；TUI 节点包（amd64 / arm64 / armv7；deb/rpm/pkg 为 amd64 / arm64） | 图形客户端托盘需要 AppIndicator；deb/rpm/pkg 安装后自动注册 systemd 服务。 |
| Android 7.0 及以上 | APK | 支持 arm64-v8a 与 x86_64；请从官网下载已签名的正式安装包。 |
| 全志 V3s | ARMv7 tar.gz 或 opkg 包 | TUI 节点版本为 0.7.5 系列，附带 BusyBox 服务支持。 |
| Docker | TUI 镜像归档（amd64 / arm64） | 使用 `docker load` 导入镜像。 |

桌面和 Android 客户端当前版本为 **26.1**，TUI 节点与 Docker 包为 **0.7.5**。各平台文件、最新版本和 SHA-256 校验值以官网下载页为准。发布操作见 [GitHub Release 构建清单](docs/MULTIPLATFORM_RELEASES.md#github-release-构建清单)，平台详情见[多平台发布说明](docs/MULTIPLATFORM_RELEASES.md)。

### Linux 安装包

Linux 桌面客户端提供 `deb`、`rpm` 和 `pkg.tar.zst`。从 [Build release packages](https://github.com/Gullord/Gullix/actions/workflows/release.yml) 的 `desktop-linux-amd64` 或 `desktop-linux-arm64` 产物下载对应架构的安装包：

~~~sh
sudo apt install ./Gullix-<version>-linux-amd64.deb
sudo dnf install ./Gullix-<version>-linux-amd64.rpm
sudo pacman -U ./Gullix-<version>-linux-amd64.pkg.tar.zst
~~~

桌面包装入 `/opt/gullix`，并提供 `/usr/bin/gullix`、应用菜单项和 systemd **用户**服务 `gullix-core.service`。安装脚本会全局启用该服务；首次在客户端创建身份后，服务在下次登录时启动，当前会话也可执行 `systemctl --user start gullix-core.service`。用户服务与 GUI 共用 `~/.local/share/top.t2t.gullix.gullix_desktop/Gullix`，但以普通用户运行，TUN 组网仍需管理员权限。若服务正在运行，GUI 会直接连接，停止核心请使用 `systemctl --user stop gullix-core.service`。

无图形界面的节点包提供同名格式的 `gullix-node` 包。从 [Build and verify Gullix TUI](https://github.com/Gullord/Gullix/actions/workflows/tui.yml) 的 `gullix-tui-linux` 产物下载：

~~~sh
sudo apt install ./Gullix-node-<version>-linux-amd64.deb
sudo systemctl status gullix-core.service
sudo gullix-tui --data-dir /var/lib/gullix --status
~~~

节点包装入 `/usr/lib/gullix`，首次安装会在 `/var/lib/gullix` 创建 root 身份并启用、启动系统级服务 `gullix-core.service`。卸载会停止并禁用服务，但保留 `/var/lib/gullix`。桌面包与节点包都会监听 `127.0.0.1:9000`，因此互相冲突；需要 TUN 常驻组网时使用节点包。

<p>
  <a href="https://2t2t.top/download.html"><img alt="从 Gullix 官网下载" src="https://img.shields.io/badge/下载-Gullix%20官网-1F6FEB?style=for-the-badge" height="36"></a>
  <a href="https://github.com/Gullord/Gullix/releases/latest"><img alt="查看 GitHub 最新发布" src="https://img.shields.io/badge/GitHub-最新发布-181717?style=for-the-badge&logo=github" height="36"></a>
</p>

## 快速开始

### 桌面客户端

~~~powershell
git clone https://github.com/Gullord/Gullix.git
cd Gullix/gullix-windows
flutter pub get
./scripts/build-core.ps1
flutter run -d windows
~~~

首次启动时创建身份或选择已有数据目录，随后按提示导入账号服务分配的激活 Key。设备私钥、激活 Key、本机 IPC PassKey 与设备 token 各自承担不同职责，不能互相替代。

客户端默认连接官网账号服务 `https://2t2t.top`（定义在 `account/client.go`）。可在 [官网](https://2t2t.top) 注册账号、完成邮箱验证并获取激活 Key。需要使用自建服务时，在启动客户端前设置环境变量：

~~~powershell
$env:GULLIX_PORTAL_URL = 'https://portal.example.com'
~~~

开发地址只允许回环 HTTP，其他地址必须使用 HTTPS。

### 灯塔

自建灯塔需要一台有公网 UDP 入口的 Linux 主机。安装脚本启动服务并打印灯塔信息。请将名称、公网 UDP 地址和灯塔公钥发送至 **admin@2t2t.top**。管理员审核通过后，灯塔会加入官网的[公共灯塔池](https://2t2t.top/lighthouse-pool.html)。部署步骤、限速与故障排查见 [灯塔部署手册](gullix-source/Gullix-core-main/deploy/lighthouse/README.md)。

## 系统架构

| 组件 | 职责 |
| --- | --- |
| 网络核心 | 节点身份、QUIC 链路、白名单信任、灯塔发现、事件通知、TCP/UDP 转发与 TUN 接口 |
| 桌面客户端 | 通过 TLS gRPC 操作本机核心，管理设备、服务、状态、主题与托盘，并托管核心进程 |
| 终端工作台 | 通过本机 TLS gRPC 管理节点、服务与接入审批，支持自行启动核心或连接已运行的核心 |
| 账号服务 | 注册、邮箱验证、激活 Key 签发、设备绑定与启动前状态校验（独立部署） |
| 灯塔 | 按公钥提供地址发现与连接引导，启用中继时可转发流量。设备访问由双方授权 |

核心与本机界面使用独立的控制协议，节点间协议与本地 gRPC 控制接口分开定义；初始化器显式创建数据目录与设备身份，并拒绝覆盖已有身份。协议细节与连接流程见 [架构与工作流程](docs/ARCHITECTURE.md)。

## 从源码构建

| 依赖 | 版本与用途 |
| --- | --- |
| Go | 模块声明 `go 1.27.0`；构建核心、初始化器与 TUI |
| Flutter / Dart | 发布构建使用 Flutter 3.47.6，Dart `>=3.10.0 <4.0.0`；构建桌面与 Android 客户端 |
| Visual Studio 2022 / Build Tools | C++ 桌面开发组件、MSVC、CMake、Windows SDK；Windows 客户端 |
| Inno Setup 6 | 生成 Windows 安装向导 |
| Android SDK 36 / NDK 28.2.13676358 / JDK 17 | 构建 APK |

~~~powershell
# Windows 图形客户端与安装包（在仓库根目录运行）
./gullix-windows/scripts/build-windows.ps1

# Go 核心、身份初始化器和 TUI
cd gullix-source/Gullix-core-main
New-Item -ItemType Directory -Path dist -Force
go build -trimpath -o dist/gullix-core.exe .
go build -trimpath -o dist/gullix-init.exe ./cmd/init
go build -trimpath -o dist/gullix-tui.exe ./cmd
~~~

~~~bash
# Linux / macOS 桌面客户端
bash gullix-windows/scripts/build-desktop.sh
~~~

~~~powershell
# Linux 节点包（在仓库根目录用 PowerShell 运行）
./gullix-source/Gullix-core-main/deploy/node/build-release.ps1 -Version 0.7.5
~~~

工作目录含中文或非 ASCII 字符时，用独立英文目录暂存构建：

~~~powershell
./gullix-windows/scripts/build-release-ascii.ps1 -BuildRoot 'C:/GullixBuild' -Flutter 'C:/path/to/flutter/bin/flutter.bat'
~~~

Windows 构建脚本按相对路径定位核心源码，保持仓库现有目录关系即可。需要 TUN 时另行准备与目标架构匹配的 Wintun 运行库，并保留其发行许可；macOS 的 Developer ID 签名与公证需要账号持有者的凭据，当前发布使用 ad hoc 签名。

## 仓库结构

~~~text
Gullix/
├── gullix-source/Gullix-core-main/      # Go 网络核心
│   ├── main.go                         # 常驻核心入口
│   ├── cmd/                            # TUI 入口、身份初始化与账号工具
│   ├── tui/                            # 终端界面与核心进程管理
│   ├── account/  auth/  desktopinit/    # 账号接口、密钥签名、数据目录初始化
│   ├── engine/  core_grpc/  jetty_grpc/ # 本机控制接口与节点间协议
│   ├── jetty_nat/                      # 网络、发现、信任与转发
│   ├── tun/                            # 虚拟网卡与隧道
│   ├── integration/                    # 真实核心进程集成测试
│   └── deploy/                         # 灯塔、节点与 V3s 部署材料
├── gullix-windows/                     # Flutter 客户端（Windows/Linux/macOS/Android/web）
│   ├── lib/core/  lib/ui/              # 网关与状态、界面
│   ├── scripts/  installer/            # 核心、GUI、安装包与联调脚本
│   └── test/                           # 界面、状态与核心接入测试
├── docs/                               # 架构、发布与验证文档
└── .github/workflows/                  # 发布、TUI、V3s 与发布校验流水线
~~~

## 测试与验证

~~~powershell
# 网络核心
cd gullix-source/Gullix-core-main
go test ./...
go vet ./...

# 客户端：从仓库根目录进入该模块
cd gullix-windows
flutter analyze
flutter test
./scripts/verify-integration.ps1
~~~

Windows 原生集成测试与灯塔测试需要分别启用 `GULLIX_NATIVE_SMOKE=1` 和 `GULLIX_LIGHTHOUSE_SMOKE=1`，Go 进程集成测试由 `GULLIX_TEST_BINARY` 指定核心程序。默认 `go test` 不能替代这些显式启用的进程测试；账号接口联调需要独立的账号服务实例，凭据保存在源码库外。测试范围与已验证/未验证项见 [验证记录](docs/VERIFICATION.md)。

## 安全与数据管理

- 设备私钥在本机生成和保存，不要通过消息或源码分享。
- 本地控制接口使用 TLS 与 PassKey，绑定地址应保持在回环接口。
- 灯塔固定公钥负责发现服务的身份校验；灯塔授权不替远端设备授予业务访问权限。
- 数据库、真实邮件配置、设备凭据、SSH 私钥与生产环境文件不提交到仓库。
- 诊断日志可能包含设备名、公钥或网络地址，应按运维数据保管，并定期备份数据目录。

仓库仅保留无真实私钥的配置模板，根目录与各模块 `.gitignore` 排除运行数据、缓存与分发文件。

## 当前限制

1. 跨运营商、多层 NAT 与严格防火墙环境的连接仍需逐项验证，灯塔无法保证任意网络都可打洞。
2. 自建灯塔按发起设备公钥限制中继速率，官网中继使用账号流量额度。
3. TUN、路由与 hosts 操作涉及系统权限，真实虚拟网卡场景需独立验收。Windows 的 TUN 直连入站规则由客户端/核心自动维护并可在设置中诊断（见 [Windows TUN 直连服务](docs/WINDOWS_TUN_DIRECT.md)）；Linux 仍需手工配置防火墙，macOS 未做自动规则管理。
4. 设备解绑会阻止后续认证，但已运行的核心没有实时强制下线机制。
5. Windows 安装包签名、完整人工桌面验收及更多环境兼容性仍可完善。
6. 全志 V3s 完整系统位于 `hardware` 分支，主仓库提供 armv7 节点软件与 BusyBox 服务，实机验证待完成。
7. 账号激活依赖外部账号服务，本仓库不包含该服务的实现与部署材料。

## 鸣谢与来源

Gullix 能够运行，首先归功于最初把这些技术公开出来的人。

**[X140J/Gullix-core](https://github.com/X140J/Gullix-core)** 是 Gullix 网络核心的起源项目：节点身份、QUIC 链路、灯塔发现与服务转发的早期设计来自这里，本仓库的 `gullix-source/Gullix-core-main` 在其基础上继续演进。感谢 [X140J](https://github.com/X140J) 及其贡献者的工作——这些公开的源码与思路，让个人设备直连、服务共享和私有网络探索成为可以复现、可以改进的工程问题。本项目的提名与后续修订均以这份原始实现为基础，相关版权声明与许可一并保留。

| 项目 | 与本项目的关系 |
| --- | --- |
| [X140J/Gullix-core](https://github.com/X140J/Gullix-core) | 网络核心的原始实现与设计来源 |
| [quic-go](https://github.com/quic-go/quic-go)、[gRPC-Go](https://github.com/grpc/grpc-go) 等 | Go 侧网络与接口依赖，许可见各模块 `go.mod` / `go.sum` |
| Flutter 及插件 | 客户端框架与桌面集成，许可见 `pubspec.lock` 与 Flutter 许可页 |

各源文件的原始版权声明与 AGPL 许可一并保留，部分文件标注 `AGPL-3.0-or-later`。完整来源索引见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 [客户端模块说明](gullix-windows/THIRD_PARTY_NOTICES.md)。

## 参与贡献

<a href="https://afdian.com/a/gullix">
  <img src="docs/images/sponsor-zh.svg" alt="请我们喝一杯咖啡（爱发电）" width="100%" height="52">
</a>

给仓库点一个 Star 是最简单的支持方式。开发环境、提交与代码约定见 [开发指南](CONTRIBUTING.md)。问题与建议请提交到 Issues；安全问题请通过仓库所有者提供的私有渠道报告，不要公开披露未修复的漏洞。

## 许可证

Gullix 以 [GNU Affero General Public License v3](LICENSE) 发布，网络核心部分文件为 AGPL-3.0-or-later。
