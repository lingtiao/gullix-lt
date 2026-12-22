# Multi-platform releases

Gullix 0.7.5 distributes desktop clients, Linux deb/rpm/Arch packages, an
Android APK, node packages with TUI, V3s software and Docker TUI images. Keep the account and web portal source
private and publish reviewed binary packages and license notices to the download
server.

## GitHub Release 构建清单

发布 GitHub Release 时，**Build and attach GitHub Release packages** 会从该
Release 的标签提交运行 [`release.yml`](../.github/workflows/release.yml)，构建客户端、
节点和 Docker 镜像。先把工作流合入发布分支，再更新
[`gullix-windows/pubspec.yaml`](../gullix-windows/pubspec.yaml) 的版本和 Android
构建号。例如标签 `v26.2` 对应应用版本 `26.2.0+18`。保存 Release 草稿后，点击
**Publish release** 才会自动触发。

| 平台 | 架构 | 构建产物 | 发布方式 |
| --- | --- | --- | --- |
| Windows 图形客户端 | amd64、arm64 | 安装 `.exe`、便携 `.zip` | 自动附到 Release |
| macOS | Universal（Intel、Apple Silicon） | `.dmg` | 自动附到 Release，使用 ad hoc 签名 |
| Linux 图形客户端 | amd64、arm64 | `.tar.gz`、`.deb`、`.rpm`、`.pkg.tar.zst` | 自动附到 Release |
| Linux TUI 节点 | amd64、arm64、armv7、x86（32 位） | `.tar.gz`，amd64、arm64 和 x86 另有 `.deb`、`.rpm`、`.pkg.tar.zst` | 自动附到 Release |
| Windows TUI | amd64、arm64、x86（32 位） | 安装 `.exe` | 自动附到 Release |
| Docker TUI | amd64、arm64 | 镜像 `.tar.gz` | 自动附到 Release |
| 全志 V3s 应用 | armv7 | BusyBox 节点 `.tar.gz`、opkg `.ipk`（gzip tar，修订号 `2`） | 通过 Cortex-A7 仿真验证后自动附到 Release |
| Android | arm64-v8a、x86_64 | 未签名的双架构 `.apk` | 从 Actions 的 `android-unsigned` 下载，使用发布密钥签名和验签后手动上传 |
| 全志 V3s 内核 | armv7 | 内核和配套模块归档 | 手动运行 **Build and verify Gullix V3s updates**，上板验证后上传 |

Release 附件共用一个 `SHA256SUMS` 文件，每行记录一个文件的 SHA-256 与文件名。
同一次运行里构建通过的平台可以照常上传。部分构建失败时，在 Actions 中重跑失败的
任务即可补包，已有同名安装包会保留。手动补传签名 APK 或其他附件后，可用有仓库
写权限的 GitHub CLI 从仓库根目录重新生成并上传清单。

```bash
export GITHUB_REPOSITORY=Gullix-Development-Team/Gullix
export RELEASE_TAG=v26.3
RELEASE_ID=$(gh api "repos/$GITHUB_REPOSITORY/releases/tags/$RELEASE_TAG" --jq .id)
export RELEASE_ID
bash .github/scripts/publish-release-checksums.sh
```

如需 Developer ID 签名和 Apple 公证，请用发布方凭据处理 DMG。

如果仓库启用了不可变 Release，发布后包会留在 Actions。要在发布前准备文件，
可以先推送标签，再用下面的命令从该标签构建，下载产物并上传到 Release 草稿。
这个手动入口仅构建产物。

```bash
gh workflow run publish-release.yml --ref v26.2
```

官网仍需单独部署，见 [Verification and deployment](#verification-and-deployment)。

## Build

Use **Build release packages** in GitHub Actions for Windows amd64/arm64,
Linux amd64/arm64 desktops, the macOS universal app, the Android APK and
Docker TUI archives. Select `all` or `tui` to build the Windows TUI and Linux
node packages, including x86. The **Test Gullix TUI** workflow runs Go unit tests on Linux
and Windows for pushes and pull requests that touch the core or its workflows.

Push a version tag such as `v26.1` to run **Build and verify Gullix TUI release**.
It builds the Linux node packages, Windows TUI installers and V3s packages from
that tag, using `26.1` as the package version. To rebuild an existing tag,
dispatch the same workflow with `source_tag` set to the tag and **Upload verified
packages for download** enabled. Verified workflow artifacts are available for
seven days. Stage the release on the download server after verification.

Local Windows builds use `gullix-windows/scripts/build-windows.ps1` with
`-Architecture amd64` or `arm64`. Use `build-release-ascii.ps1` when the source
path contains non-ASCII characters. Go 1.27, Flutter 3.47.6, Visual Studio C++
tools and Inno Setup 6.7+ or 7 are required (CI pins 7.1.1). Pass the
ISCC.exe path with `-InstallerCompiler` when it is not auto-detected. ARM64
requires the corresponding VS tools.
Both Windows bundles include the official Wintun driver matching their CPU,
with a pinned archive SHA-256 and the driver license.

To build a tagged Linux graphical release, select `linux-desktop` under **Build
release packages** and enter the release tag in `linux_source_tag`. The amd64
and arm64 jobs each package the Flutter client and native core, then open the
packaged app on Xvfb to verify it displays a window. Extract the matching
`Gullix-<version>-linux-<architecture>.tar.gz` into its own directory and run
`./gullix_desktop` from that bundle. Linux bundles built on Ubuntu 24.04 need
compatible user-space libraries, including GTK 3.

Run `bash gullix-windows/scripts/build-desktop.sh` on Linux or macOS. Linux
requires GTK3 development libraries, CMake, Ninja, Clang and Ayatana appindicator.
macOS requires Xcode. Its DMG uses a universal Go runtime and ad hoc signing;
Developer ID signing and Apple notarization require the owner's credentials.
The macOS release requires macOS 13 or later, matching the Go 1.27 runtime.
Enabling TUN in the graphical client requests administrator authorization for
an on-demand helper that opens and configures macOS utun interfaces. The core
and its data directory remain under the signed-in user. A new core process
requires new authorization. The macOS verification workflow checks the helper
and real utun setup with a non-root test process and a privileged subprocess.

Build headless Linux amd64/arm64/armv7/x86 archives with:

```powershell
./gullix-source/Gullix-core-main/deploy/node/build-release.ps1 -Version 0.7.5
```

These contain a network core, initializer and TUI, not a graphical client.
Unix executable permissions are explicitly set when packaging on Windows.

### Linux distro packages

Linux release artifacts also include `deb`, `rpm` and Arch Linux
`pkg.tar.zst` packages built with nFPM `v2.49.1`. The desktop package `gullix`
wraps the existing Flutter bundle, while `gullix-node` wraps the headless core,
initializer and TUI. Build them from the already-produced bundles:

```bash
go install github.com/goreleaser/nfpm/v2/cmd/nfpm@v2.49.1
export PATH="$(go env GOPATH)/bin:$PATH"

bash packaging/linux/build-packages.sh \
  --component desktop --version 26.1.0 --arch amd64 \
  --bundle gullix-windows/dist/Gullix-26.1.0-linux-amd64.tar.gz

bash packaging/linux/build-packages.sh \
  --component node --version 0.7.5 --arch amd64 \
  --node-dir gullix-source/Gullix-core-main/dist/node/Gullix-node-0.7.5-linux-amd64
```

The desktop package installs the bundle under `/opt/gullix`, a launcher at
`/usr/bin/gullix`, the desktop entry, the icon and a systemd **user** unit
`gullix-core.service`. The post-install script runs
`systemctl --global enable gullix-core.service`, so the unit starts for each
user at login after
`~/.local/share/top.t2t.gullix.gullix_desktop/Gullix/config/core.ini` exists.
The service shares the GUI's per-user identity. It runs without root and
therefore cannot enable TUN; use the node package for a persistent TUN-capable
node. When the user service is running, the GUI attaches to it instead of
starting another core.

The node package installs under `/usr/lib/gullix` and exposes
`gullix-core`, `gullix-init` and `gullix-tui` in `/usr/bin`. Its post-install
script creates a root-owned identity in `/var/lib/gullix` (unless one already
exists) and enables and starts the system unit `gullix-core.service`. Removal
disables and stops the service but preserves `/var/lib/gullix`. The two package
names conflict because both would bind `127.0.0.1:9000`.

The standalone build workflows upload packages and `SHA256SUMS` as workflow
artifacts. The Linux desktop build checks deb/rpm/Arch metadata,
installs the desktop `.deb` on Ubuntu, launches the installed `/usr/bin/gullix`
on Xvfb, and checks that removal cleans up `/opt/gullix` and the global user-unit
enablement. The TUI workflow does the same structural checks for node packages,
then installs the node `.deb`, verifies the service and TUI status, checks that
reinstalling preserves the identity, and checks that removal stops the service
while keeping the data directory.

## Android

Use Android SDK 36, Build Tools 36.0.0, NDK 28.2.13676358 and JDK 17 with
Go 1.27 and Flutter 3.47.6. Build from the repository root in PowerShell:

```powershell
./gullix-windows/scripts/build-android.ps1 -AndroidSdk $env:ANDROID_HOME
```

The unsigned APK includes the Flutter client and native Gullix runtime for
`arm64-v8a` and `x86_64`. Android 7.0 (API 24) or later is required. The app
supports TCP and UDP service forwarding while the core is running. To test
virtual networking, connect and trust two devices, enable TUN on both, and
accept the Android VPN prompt. From a separate app, connect to the peer's
virtual IPv4 address shown in its device details. Verify that ordinary
internet connections and local service mappings work with TUN enabled. Use an
ASCII checkout path on Windows if Flutter's build dependencies reject the
original path.

Align and sign the APK with Android Build Tools and the distribution keystore.
Keep the keystore and credentials in the operator's secure release storage. Use
the same certificate for future updates with application ID `top.gullix.client`,
and increment `versionCode` in `gullix-windows/pubspec.yaml` with every release.
Verify the signature with `apksigner verify --print-certs` and install the signed
APK to test identity creation and the embedded runtime before publishing.

For installations of an earlier release signed with a different operator-owned
key, publish a separate compatibility APK from the same aligned build. Create
a signing lineage with the previous and current keys using `apksigner rotate`.
Allow the previous certificate's installed-data and signature-permission
capabilities for the upgrade, and disable shared-UID, rollback and authenticator
capabilities for that signer. Sign the compatibility APK using both keys with
`--lineage` and `--rotation-min-sdk-version 28`. Android 9 or later rotates to
the release certificate. Android 7 and 8 use the previous certificate and need
the compatibility APK for subsequent updates. Use `apksigner verify` at the
minimum API level and at API 28, then test overwrite installs from both the
previous and current signers with their corresponding APKs. Keep the official
APK signed with the distribution key across all supported API levels.

## V3s

The `hardware` branch at `1d769bdabe7fa0b156e184cb528f21fbf442188a` describes
an Allwinner V3s ARMv7 Cortex-A7 system with BusyBox init and persistent SD
storage. The armv7 node archive includes a BusyBox service and installer that
preserve `/var/lib/gullix`. The original 5.2.0-v3s-custom kernel has TUN and IPv6
disabled. The application runs on that kernel for ordinary node and service
forwarding. The separate kernel update enables TUN and IPv6.

Run **Build and verify Gullix V3s updates** to produce application and kernel
artifacts. The workflow uses the current product version and an opkg revision
such as `0.7.5-2` so opkg can upgrade an earlier package of the same product
version. The terminal still reports the product version. Install the `.ipk`
with `opkg install ./PACKAGE.ipk` or run `install-v3s.sh` from the extracted
application tarball. Run `/usr/local/bin/gullix-tui --data-dir /var/lib/gullix`
as root to attach to the BusyBox service. On V3s, the service waits in the
background until the clock reaches January 1, 2026 UTC before generating its
local control certificate. A valid RTC allows the core to start offline.

The kernel build applies the hardware branch's patch and DTS to the pinned
Lichee Pi Linux 5.2 revision with the V3s Ethernet and USB device-tree nodes.
It produces `5.2.0-v3s-custom-tui` and its matching modules.
Keep the current SD card or a backup available for recovery. With the card
mounted offline, install the release-specific `lib/modules/` tree on the ext4
root partition before copying `boot/zImage` and `boot/sun8i-v3s-myboard.dtb` to
the FAT boot partition. The existing `boot.scr` loads those filenames. Keep
`boot.scr`, U-Boot and the existing `/var/lib/gullix` directory in place.

After boot, check `uname -r`, `/dev/net/tun`, IPv6 and the interfaces used by the
board. Check the Wi-Fi module, the Gullix service and a TUN peer connection before
rolling out to other cards. The soft Go memory limit is 24 MiB. The workflow
exercises the ARMv7 application under Cortex-A7 emulation and checks the device
tree and module version. Physical-board memory, connectivity and reboot checks
are required before claiming hardware validation.

## Verification and deployment

Run core tests and vet, Dart analysis and Flutter tests before publishing.
Verify archive architecture, executable modes, initialization, core startup and
graceful shutdown. Native desktop tests require an actual platform runner.
Publish only successful artifacts and maintain checksums. Website buttons must
distinguish graphical clients, headless nodes, Docker archives and unavailable
platforms. Never turn a placeholder into a link before its artifact exists.

## Distribution interfaces

Release bundles must include architecture information, licenses and SHA-256
checksums. Linux deb/rpm/Arch assets keep `amd64`/`arm64` in their file names
while package metadata uses native names (`x86_64`/`aarch64` for RPM and Arch).
Desktop applications, headless nodes, distro packages and container archives
have separate installation requirements. The `gullix` and `gullix-node`
packages must not be installed together. OpenWrt 25.12 and later use apk/`.apk`; earlier OpenWrt releases use
opkg/`.ipk`. Both packages are built from the same static binaries.

The V3s opkg architecture is
`v3s_armv7_glibc`; its `.ipk` is an OpenWrt-style gzip-compressed tar archive
(not a Debian ar archive), and the package and tarball install the same ARMv7
runtime.

`scripts/build-image-registry.py` in the website module generates a read-only
OCI registry from verified Buildx archives. Its server and image references are
operator inputs. The registry verification workflow accepts an explicit image
reference and version. It tests the interactive terminal, a persistent identity,
and core startup and shutdown on both architectures. See the
[Docker TUI guide](../gullix-source/Gullix-core-main/deploy/node/DOCKER.md).

Production download pages, publishing scripts, registry destinations, support
links and live deployment reports remain local or on the deployment server.
Source archives use the tracked technical files only.
