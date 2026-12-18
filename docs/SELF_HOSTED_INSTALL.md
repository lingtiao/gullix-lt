# Gullix 自建服务安装与设备接入说明

适用于在其他电脑上安装 Gullix 客户端并接入自建的灯塔与激活服务。

## 一、服务信息

| 项目 | 值 |
| --- | --- |
| 客户端版本 | Gullix 26.3（Windows amd64 / arm64，macOS，Linux，Android） |
| 灯塔名称 | `BHF 阿里云灯塔` |
| 灯塔地址 | `8.134.201.77:5504`（UDP） |
| 灯塔公钥 | `0f18565184b01623f5661766803de3bb85fe61547080566f0f4aea70a7dcc5f6` |
| 激活服务地址 | `https://active.lt12138.top` |
| 自建激活 Key | `GX1-<自建激活Key>` |
| 灯塔部署主机 | 阿里云 `8.134.201.77`（Ubuntu 22.04，`gullix-lighthouse.service`） |
| 激活服务主机 | `BHF-b` `203.88.112.227`（Ubuntu，`gullix-activation.service`，目录 `/opt/gullix-activation`） |
| 激活服务证书 | Let's Encrypt，certbot 自动续期 |

> 同一个激活 Key 激活的设备会归入同一个自建账号（用于账号状态校验和同账号设备列表）；设备之间建立连接仍需双方互换设备公钥并互相授权。

## 二、Windows 安装步骤

### 1. 下载并安装客户端

从 GitHub Releases 下载：

```text
https://github.com/Gullix-Development-Team/Gullix/releases/download/v26.3/Gullix-26.3.0-windows-amd64-Setup.exe
```

ARM 设备把文件名里的 `amd64` 换成 `arm64`。安装包对应的 SHA-256：

```text
ef53f06ba28c278d9bfdcf4e3511426bb24997d9d841b1723b086a2bd80f330a  Gullix-26.3.0-windows-amd64-Setup.exe
```

校验（PowerShell）：

```powershell
certutil -hashfile "$env:USERPROFILE\Downloads\Gullix-26.3.0-windows-amd64-Setup.exe" SHA256
```

双击安装（默认目录 `C:\Program Files\Gullix`），或静默安装：

```powershell
Start-Process -FilePath "$env:USERPROFILE\Downloads\Gullix-26.3.0-windows-amd64-Setup.exe" `
  -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-' -Verb RunAs -Wait
```

### 2. 设置自建激活服务地址（关键）

Gullix 客户端默认连接官方账号服务 `https://2t2t.top`，需要让每个使用自建激活的电脑都带上环境变量：

```powershell
setx GULLIX_PORTAL_URL "https://active.lt12138.top"
```

或者（立即广播给新进程）：

```powershell
[Environment]::SetEnvironmentVariable('GULLIX_PORTAL_URL','https://active.lt12138.top','User')
```

设置后重新打开客户端（从开始菜单重新启动即可生效）。验证环境变量：

```powershell
[Environment]::GetEnvironmentVariable('GULLIX_PORTAL_URL','User')
```

### 3. 创建设备身份并激活

1. 启动 Gullix，首次进入选择“创建身份”，填写设备名称（例如 `我的电脑`）。
2. 在激活页输入激活 Key：

   ```text
   GX1-<自建激活Key>
   ```

3. 激活成功后客户端进入主界面。

如果通过命令行激活（数据目录以本机实际为准，默认在 `%APPDATA%\Gullix\Gullix\Gullix`）：

```powershell
$init = "C:\Program Files\Gullix\runtime\gullix-init.exe"
$data = "$env:APPDATA\Gullix\Gullix\Gullix"

# 仅在尚未创建身份时执行一次
& $init --dir $data --name "我的电脑"

# 写入激活 Key
"GX1-<自建激活Key>" |
  & $init --dir $data --account activate

# 校验
& $init --dir $data --account check
```

### 4. 配置自定义灯塔

打开客户端：**设置 → 自动寻址 → 选择灯塔 → 自定义灯塔**，填写：

- 名称：`BHF 阿里云灯塔`
- 地址：`8.134.201.77:5504`
- 公钥：`0f18565184b01623f5661766803de3bb85fe61547080566f0f4aea70a7dcc5f6`

保存后等待探测，显示“发现服务可用”即表示灯塔已连接。

### 5. 设备互通

1. 在两台电脑的客户端里分别复制自己的**设备公钥**（64 位十六进制）。
2. 各自在“添加设备”中填入对方公钥并授权（可先“仅授权，等待对方”）。
3. 从一端选择“通过公钥发现”发起连接；直连/打洞失败时会自动尝试经灯塔中继（两端需在同一座支持中继的灯塔上，当前灯塔 `CommunityRelay = true`）。
4. 需要虚拟组网（TUN）时：
   - 两端都启用 TUN；
   - Windows 用**管理员身份**运行客户端；
   - 在“设置 → 家庭内网 VPN”可共享/接入私有 IPv4 网段。

## 三、Linux / macOS / Android 简要说明

- 桌面客户端：从 GitHub Releases 下载对应平台包安装（Linux 还提供 deb/rpm/pkg.tar.zst 和 TUI 节点包，macOS 为 Universal DMG）。
- 启动前设置环境变量：

  ```sh
  export GULLIX_PORTAL_URL="https://active.lt12138.top"
  ```

  或写入 shell 配置 / 桌面启动器环境。
- 激活、灯塔配置与 Windows 相同。
- 无图形界面的机器可以用 TUI：

  ```sh
  gullix-tui
  # 设备 → 灯塔 按 a；或命令面板：
  :lighthouse 8.134.201.77:5504 0f18565184b01623f5661766803de3bb85fe61547080566f0f4aea70a7dcc5f6 "BHF 阿里云灯塔"
  ```

- Android 客户端支持 arm64-v8a / x86_64；自建激活服务地址需要通过构建/配置注入，官方 APK 默认走官方账号服务。

## 四、验证与排查

```powershell
# 激活服务是否可用（返回 400 且内容为设备公钥无效，表示服务正常）
curl.exe -s -X POST https://active.lt12138.top/api/device/challenge -H "Content-Type: application/json" -d "{}"

# 检查本机激活状态
& "C:\Program Files\Gullix\runtime\gullix-init.exe" --dir "$env:APPDATA\Gullix\Gullix\Gullix" --account check
```

常见问题：

| 现象 | 处理 |
| --- | --- |
| 提示“无法连接官网认证服务” | 确认已设置 `GULLIX_PORTAL_URL` 且重新打开客户端；确认 `https://active.lt12138.top` 可访问 |
| 提示“设备激活凭据无效” | 该设备曾用其他激活服务激活过，重新执行激活步骤覆盖 `config/account.json` |
| 灯塔显示不可用 | 确认自定义灯塔地址/公钥填写正确；客户端所在网络需放行 UDP 出站 |
| TUN 启用失败 | 以管理员身份运行客户端；确认系统已安装虚拟网卡驱动（安装包自带 Wintun） |
| 校验激活 Key 失败 | 必须是 `GX1-` 开头 + 64 位十六进制，共 68 个字符 |

## 五、服务器运维备忘（BHF-b）

```sh
ssh -p 11022 root@203.88.112.227

systemctl status gullix-activation
journalctl -u gullix-activation -f
systemctl restart gullix-activation

# Nginx / 证书
nginx -t && systemctl reload nginx
certbot certificates
```

- 激活服务数据：`/opt/gullix-activation/state.json`（包含设备 token 与绑定关系，权限 600，请勿外泄，定期备份）。
- 服务端代码：`/opt/gullix-activation/server.js`。
- 任何形如 `GX1-<64位十六进制>` 的 Key 都可以在该服务上激活；自用场景请保管好 Key，不要把 `state.json` 公开。
- 调整激活 Key 或服务代码后，重启 `gullix-activation` 生效。

## 六、相关仓库文件

- 客户端源码：`gullix-windows/`
- 核心源码：`gullix-source/Gullix-core-main/`
- 激活服务本地副本与 Key：`activation-server/`
- 本机 Web 设备管理控制台：`web-console/`
