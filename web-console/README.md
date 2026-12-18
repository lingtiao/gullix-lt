# Gullix 本机 Web 控制台（个人设备管理）

轻量本机网页，通过核心的 TLS gRPC 接口管理自己的设备。只监听 `127.0.0.1:8787`。

## 启动

```sh
cd web-console
npm install
node server.js --data-dir "C:\path\to\Gullix"
```

- 不传 `--data-dir` 时依次读取环境变量 `GULLIX_DATA_DIR`、各平台默认的 Gullix 应用数据目录。
- 端口可用环境变量 `GULLIX_CONSOLE_PORT` 修改。
- 需要核心已启动（存在 `config/core.ini` 与 `config/control-cert.pem`）。

浏览器打开 <http://127.0.0.1:8787>。

## 功能

- 查看本机身份、版本、TUN 状态、网络概览、已连接设备
- 添加/移除设备信任、按公钥或地址发起连接、断开/重连/移除设备
- 发布与删除本机 TCP/UDP 服务、查看并停止活跃转发
- 屏蔽/解除屏蔽设备、编辑转发目标地址黑名单

## 实现

- `server.js`：读取 `config/core.ini`（`KeyConfig.PassKey`、`CommonConfig.CoreGRPCAddr`）与 `config/control-cert.pem`，
  建 TLS gRPC 客户端，每个请求带 `x-gullix-key` 元数据；对外暴露 `/api/overview` 与 `/api/action/<name>`。
- `public/index.html`：单页界面，每 8 秒轮询 `/api/overview`。
- 协议定义来自 `gullix-source/Gullix-core-main/core_grpc/core_api.proto`。
