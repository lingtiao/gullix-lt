# Gullix 桌面客户端

面向个人设备的 Flutter 桌面客户端。使用项目提供的海鸥 Logo，提供侧栏与卡片界面，通过带本地密钥鉴权的 TLS gRPC 接入现有 Go 核心。

## 运行方式

需要 Flutter SDK、Git、Go（核心 go.mod 指定工具链），以及 Visual Studio 2022 / Build Tools 的“使用 C++ 的桌面开发”工作负载、MSVC x64/x86 工具、CMake 与 Windows SDK。Windows 需开启开发者模式，以便 Flutter 创建插件符号链接。

```powershell
cd gullix-windows
flutter pub get
.\scripts\build-core.ps1
flutter run -d windows
```

如果 go 没有在 PATH 中：

```powershell
.\scripts\build-core.ps1 -Go 'C:\Program Files\Go\bin\go.exe'
```

浏览器审核界面与交互：

```powershell
.\scripts\preview.ps1
```

浏览器版本始终为**演示模式**，页面固定显示提示；数据与操作只存在于当前页面，不访问真实设备。Windows 客户端默认接入真实核心，不加载示例设备。

## 主要功能

- 总览：核心状态、在线设备、转发服务、实时 UDP 收发速率、最近活动。
- 设备：地址连接、公钥发现、收藏、详情、重连、断开、移除、信任管理。
- 服务：分别管理远端服务映射与本机 TCP/UDP 服务发布；远端映射绑定回环端口。
- 设置：明暗/系统主题、修改设备名称（重启生效）、Windows 自启动、关闭留托盘、诊断记录。
- 首次使用：明确创建新身份或选择已有数据目录；初始化器拒绝覆盖身份文件。
- 支持在设置中启用 TUN 虚拟组网；双方必须互相信任、均开启 TUN，并满足管理员权限和 Wintun 要求。

## 配置与运行边界

默认数据存储在当前用户应用支持目录下的 Gullix 子目录。设置页显示实际位置。已有配置使用“选择数据目录”接入，目录内应包含 `config/core.ini`。

核心和初始化器分别为 `runtime/gullix-core.exe` 与 `runtime/gullix-init.exe`。开发时从工作目录 runtime 查找，打包后从客户端 EXE 旁的 runtime 查找。核心使用数据目录作为工作目录，不污染安装目录。

每次核心启动会生成 TLS 证书，并仅导出公有证书到 `config/control-cert.pem`。客户端信任该证书，所有普通请求与订阅携带本地 PassKey。不会关闭 TLS 验证。私钥和通信密钥不显示在界面或初始化器输出中。

默认开启设备白名单。本地核心关闭旧的一次性自动连接，由 Windows 客户端负责灯塔候选池获取、公钥固定校验、发现服务探测和重连。双方仍需核对设备公钥并互相信任。灯塔仅承担发现权限，不授权访问发布服务，也不提供自动中继。

客户端只停止自己启动的核心，独立运行的核心需要在原启动程序中退出。关闭窗口默认留在托盘；从托盘退出时，停止本客户端启动的核心。托盘初始化失败时，窗口关闭会退出程序。

图形设置支持设备名称和 TUN 开关，并保留其他配置与身份。其他网络配置请先关闭核心再编辑 INI。首次创建身份后导入账号服务分配的 Key，启动核心前联网验证设备状态。设备私钥保存在本机，激活 Key 不写入命令行或配置，只保存独立设备凭据。账号服务由独立部署提供，源码不在本仓库。

## 验证与打包

```powershell
flutter analyze
flutter test --no-pub
.\scripts\verify-integration.ps1
.\scripts\build-windows.ps1
```

### Windows 正式安装程序（Inno Setup）

`build-windows.ps1` 默认会构建核心（需要 Go）、运行 Flutter 静态检查与测试、构建 Release、打包 zip 并调用 `build-installer.ps1` 生成安装程序。Inno Setup 7（CI 固定 7.1.1）或 6.7+ 均可；`ISCC.exe` 未通过 `-InstallerCompiler` 指定时，会从 PATH、`D:\software\Inno Setup 7|6`、Program Files、`%LOCALAPPDATA%` 与卸载注册表项自动查找（优先 7，其次 6.7+）。

```powershell
# 从源码完整构建（核心、Flutter、zip、安装程序）
.\scripts\build-windows.ps1 -Flutter 'D:\software\flutter\bin\flutter.bat' -InstallerCompiler 'D:\software\Inno Setup 6\ISCC.exe'

# 本机没有 Go 时复用 runtime\gullix-core.exe 与 runtime\gullix-init.exe
.\scripts\build-windows.ps1 -SkipCoreBuild -Flutter 'D:\software\flutter\bin\flutter.bat'

# 使用 BHF-b 交叉编译或其它已有核心/初始化器目录
.\scripts\build-windows.ps1 -SkipCoreBuild -RuntimeDir 'D:\path\to\runtime' -Flutter 'D:\software\flutter\bin\flutter.bat'

# Release 已由 flutter build windows --release --no-pub 生成时，只整理运行库/Wintun/许可证、校验、打包并编译安装程序
.\scripts\build-windows.ps1 -ReuseRelease

# 仅从已有 Release 编译安装程序（版本自动读取 pubspec.yaml）
.\scripts\build-installer.ps1 -InstallerCompiler 'D:\software\Inno Setup 6\ISCC.exe'
```

默认输出到 `dist`（构建产物不提交仓库）：

- `Gullix-Windows-amd64-Setup.exe`：CI 与发布流程使用的规范名；
- `Gullix-26.3.0-windows-amd64-Setup.exe`：带当前 `pubspec.yaml` 版本的副本（`26.3.0` 随版本变化）；
- `Gullix-26.3.0-windows-amd64.zip`：便携包；
- `Gullix-Windows-Setup.exe`：amd64 兼容别名副本。

安装脚本固定 AppId（升级沿用已有安装目录，默认 `C:\Program Files\Gullix`），开始菜单快捷方式、可选桌面快捷方式、卸载入口与静默参数沿用现有行为：`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-`。打包前会校验必备文件（`gullix_desktop.exe`、`gullix_startup.exe`、`gullix_core_startup.exe`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`WINTUN-LICENSE.txt`、`data\icudtl.dat`、`data\app.so`、`runtime\gullix-core.exe`、`runtime\gullix-init.exe`、`runtime\wintun.dll`）和 PE 架构，并拒绝 `.pdb`、`.log`、`.zip`、`.bak`、`.key`、`.pem`、`.env`、`.db` 等不应分发文件。

集成测试使用本机两套临时身份与两个实际核心进程，测试证书校验、订阅鉴权、相互信任、设备连接、远端服务发现、TCP/UDP 实际数据往返、端口占用拒绝、名称持久化与 CloseCore 进程退出。不连接外部信令服务器，不触发 TUN 或 hosts/路由变更。

实际 Dart → Go 联调可以独立运行：

```powershell
$env:GULLIX_NATIVE_SMOKE = '1'
flutter test test/native_gateway_test.dart
```

## 发布与验证

当前源码版本为 0.5.0+6。支持设备仅授权与双方互信、灯塔稳定性评分和自动调度，以及双方同意的 TUN 组网。

构建与测试说明见 [仓库验证文档](../docs/VERIFICATION.md)。安装包与 runtime 需要从源码构建。

当工具链无法处理项目路径中的非 ASCII 字符时，可使用 `scripts/build-release-ascii.ps1 -BuildRoot C:\GullixBuild` 在独立英文目录构建；Flutter 不在 PATH 中时通过 `-Flutter` 指定可执行文件。

客户端默认账号服务地址见核心 account/client.go；本地开发可在启动进程前设置 GULLIX_PORTAL_URL。完整模块结构与安全边界见 [项目总览](../README.md)。

## Linux / macOS / Windows ARM64

多平台构建、依赖与发布流程见 [多平台发布说明](../docs/MULTIPLATFORM_RELEASES.md)。Linux 图形版支持 amd64/arm64；macOS 13+ 使用 Universal DMG，包含 Intel 和 Apple Silicon，采用 ad hoc 签名且尚未 Apple 公证。Windows ARM64 使用原生 ARM64 runner 构建，捆绑对应架构的官方 Wintun 驱动。
