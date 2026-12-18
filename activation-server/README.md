# Gullix 自建设备激活服务

本机最小激活服务，兼容 `account.Client`（见 `gullix-source/Gullix-core-main/account/client.go`）。

## 现状

- 已部署到国外主机 BHF-b：`/opt/gullix-activation/server.js`
- 域名与 HTTPS：`https://active.lt12138.top`（Nginx 反向代理到 `127.0.0.1:8788`，Let's Encrypt 自动续期）
- systemd 服务：`gullix-activation.service`（`systemctl status gullix-activation`）
- 状态文件（服务器）：`/opt/gullix-activation/state.json`
- 本机客户端使用环境变量：`GULLIX_PORTAL_URL=https://active.lt12138.top`
- 本机激活 Key：`activation-key.txt`（同 Key 激活的设备属于同一账号）

## 本机已停用本地服务

原先的 `127.0.0.1:8788` 本地进程和开机自启脚本已移除，各设备不再需要本地运行激活服务。

## 协议

| 路径 | 请求 | 响应 |
| --- | --- | --- |
| `/api/device/challenge` | `{key, publicKey}` 或 `{token, publicKey}` | `{challengeId, challenge}` |
| `/api/device/activate` | `{key, publicKey, name, challengeId, signature}` | Status + `token`（64 位 hex） |
| `/api/device/validate` | `{token, publicKey, name, challengeId, signature}` | Status |
| `/api/device/account-peers` | `{token, publicKey, challengeId, signature}` | `{pubkey: name}` |

- 激活 Key 格式：`GX1-` + 64 位十六进制；同一 Key 激活的设备属于同一账号。
- `signature` 为设备 Ed25519 私钥对 `challenge` 字符串字节的签名（hex）。
- 挑战有效期 2 分钟，一次性使用。
