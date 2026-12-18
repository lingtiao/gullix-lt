#!/usr/bin/env node
'use strict';

/**
 * Gullix 本机 Web 控制台（个人设备管理）
 *
 * 只监听 127.0.0.1，通过本机核心的 TLS gRPC 接口工作：
 *   - 读取数据目录下 config/core.ini 的 CoreGRPCAddr / PassKey
 *   - 使用 config/control-cert.pem 校验核心证书
 *   - 每个请求携带 x-gullix-key
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const grpc = require('@grpc/grpc-js');
const protoLoader = require('@grpc/proto-loader');

const LISTEN_HOST = '127.0.0.1';
const LISTEN_PORT = Number(process.env.GULLIX_CONSOLE_PORT || 8787);
const PROTO_PATH = [
  path.join(__dirname, 'core_api.proto'),
  path.resolve(__dirname, '../gullix-source/Gullix-core-main/core_grpc/core_api.proto'),
].find((p) => fs.existsSync(p));
if (!PROTO_PATH) {
  console.error('未找到 core_api.proto，请确认 web-console 目录完整');
  process.exit(1);
}

const packageDef = protoLoader.loadSync(PROTO_PATH, {
  keepCase: true,
  longs: String,
  enums: String,
  defaults: true,
});
const proto = grpc.loadPackageDefinition(packageDef).JettyNat;

// ---------------------------------------------------------------------------
// 数据目录定位
// ---------------------------------------------------------------------------

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if ((a === '--data-dir' || a === '-d') && argv[i + 1]) out.dataDir = argv[++i];
    else if (a === '--help' || a === '-h') out.help = true;
  }
  return out;
}

function candidateDataDirs() {
  const list = [];
  if (process.env.GULLIX_DATA_DIR) list.push(process.env.GULLIX_DATA_DIR);
  const home = os.homedir();
  if (process.platform === 'win32') {
    if (process.env.APPDATA) {
      list.push(path.join(process.env.APPDATA, 'top.t2t.gullix.gullix_desktop', 'Gullix'));
    }
    if (process.env.LOCALAPPDATA) {
      list.push(path.join(process.env.LOCALAPPDATA, 'top.t2t.gullix.gullix_desktop', 'Gullix'));
    }
  } else if (process.platform === 'darwin') {
    list.push(path.join(home, 'Library', 'Application Support', 'top.t2t.gullix.gullix_desktop', 'Gullix'));
  } else {
    list.push(path.join(home, '.local', 'share', 'top.t2t.gullix.gullix_desktop', 'Gullix'));
  }
  list.push(path.join(__dirname, 'Gullix'));
  return list;
}

function resolveDataDir(argDir) {
  const explicit = argDir || process.env.GULLIX_DATA_DIR;
  if (explicit) return path.resolve(explicit);
  for (const dir of candidateDataDirs()) {
    if (fs.existsSync(path.join(dir, 'config', 'core.ini'))) return dir;
  }
  return candidateDataDirs()[0];
}

const DATA_DIR = resolveDataDir(parseArgs(process.argv.slice(2)).dataDir);

// ---------------------------------------------------------------------------
// core.ini 解析与 gRPC 客户端缓存
// ---------------------------------------------------------------------------

function parseIni(text) {
  const sections = {};
  let section = '';
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith(';') || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.slice(1, -1).trim();
      sections[section] = sections[section] || {};
      continue;
    }
    const at = line.indexOf('=');
    if (at < 1) continue;
    let value = line.slice(at + 1).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
         (value.startsWith("'") && value.endsWith("'")))) {
      value = value.slice(1, -1);
    }
    (sections[section] = sections[section] || {})[line.slice(0, at).trim()] = value;
  }
  return sections;
}

let cached = null; // { key, client, addr, passkey }

function loadClient() {
  const iniPath = path.join(DATA_DIR, 'config', 'core.ini');
  if (!fs.existsSync(iniPath)) {
    throw new Error(`未找到 ${iniPath}，请用 --data-dir 指定 Gullix 数据目录`);
  }
  const ini = parseIni(fs.readFileSync(iniPath, 'utf8'));
  const passkey = (ini.KeyConfig && ini.KeyConfig.PassKey) || '';
  if (!passkey) throw new Error('config/core.ini 中缺少 KeyConfig.PassKey');
  const endpoint = (ini.CommonConfig && ini.CommonConfig.CoreGRPCAddr) || '127.0.0.1:9000';
  const host = endpoint.slice(0, endpoint.lastIndexOf(':')).replace(/^\[|\]$/g, '');
  if (host !== 'localhost' && host !== '127.0.0.1' && host !== '::1') {
    throw new Error(`核心控制接口必须是本机回环地址，当前为 ${endpoint}`);
  }
  const certPath = path.join(DATA_DIR, 'config', 'control-cert.pem');
  if (!fs.existsSync(certPath)) {
    throw new Error('未找到 config/control-cert.pem，请先启动一次核心');
  }
  const certMtime = fs.statSync(certPath).mtimeMs;
  const cacheKey = `${DATA_DIR}|${endpoint}|${passkey}|${certMtime}`;
  if (cached && cached.key === cacheKey) return cached;

  const rootCert = fs.readFileSync(certPath);
  const credentials = grpc.credentials.createSsl(rootCert);
  const client = new proto.CoreEngine(endpoint, credentials, {
    'grpc.max_receive_message_length': 16 * 1024 * 1024,
    // Node 的 TLS 不允许把 IP 字面量作为 SNI；核心证书同时签了 localhost。
    'grpc.ssl_target_name_override': 'localhost',
  });
  if (cached) {
    try { cached.client.close(); } catch (_) { /* ignore */ }
  }
  cached = { key: cacheKey, client, addr: endpoint, passkey };
  return cached;
}

function rpc(method, request, timeoutMs = 6000) {
  const { client, passkey } = loadClient();
  return new Promise((resolve, reject) => {
    const md = new grpc.Metadata();
    md.set('x-gullix-key', passkey);
    const deadline = new Date(Date.now() + timeoutMs);
    client[method](request || {}, md, { deadline }, (err, response) => {
      if (err) {
        const code = err.code !== undefined ? `[${err.code}] ` : '';
        reject(new Error(`${code}${err.details || err.message || '核心调用失败'}`));
      } else {
        resolve(response);
      }
    });
  });
}

// ---------------------------------------------------------------------------
// 业务操作
// ---------------------------------------------------------------------------

async function overview() {
  const [
    version, config, connections, onForwards, myForwards,
    view, blacklist, blockedAddresses, discovery,
  ] = await Promise.all([
    rpc('GetVersion', {}),
    rpc('GetCoreConfig', {}),
    rpc('GetAllConnections', { include_discovery_presence: false }),
    rpc('GetOnForwardServers', {}),
    rpc('GetMyForwardServers', {}),
    rpc('GetViewInfo', {}),
    rpc('GetPeerBlacklist', {}),
    rpc('GetForwardBlockedAddresses', {}),
    rpc('GetDiscoveryPreferences', {}),
  ]);
  const cfg = config.data || {};
  return {
    dataDir: DATA_DIR,
    version: version.Version || '',
    commit: version.Commit || '',
    platform: version.Platform || '',
    core: {
      name: cfg.Name || '',
      publicKey: cfg.PublicKey || '',
      listenPort: cfg.ListenPort || '',
      tunOn: !!cfg.TunOn,
      forwardOn: !!cfg.ForwardOn,
      whiteListMode: !!cfg.WhiteListMode,
      whitelist: cfg.Whitelist || {},
      preferIPv6: !!(discovery && discovery.PreferIPv6),
    },
    network: view.Network || '',
    connectionNum: view.ConnectionNum || 0,
    devices: connections.list || [],
    myForwards: myForwards.list || [],
    onForwards: onForwards.list || [],
    blacklist: blacklist.peers || {},
    blockedAddresses: blockedAddresses.Addresses || [],
  };
}

const actions = {
  async 'trust'(body) {
    const key = String(body.publicKey || '').trim();
    if (!/^[0-9a-fA-F]{64}$/.test(key)) throw new Error('设备公钥需为 64 位十六进制');
    return rpc('TrustPeer', {
      PublicKey: key,
      Label: String(body.label || '').trim(),
      Remove: !!body.remove,
    });
  },
  async 'connect'(body) {
    const target = String(body.target || '').trim();
    if (!target) throw new Error('请填写目标设备公钥或 host:port');
    return rpc('Connect', {
      Target: target,
      DiscoveryPublicKey: '',
      ExpectedPeerKey: String(body.expectedKey || '').trim(),
    }, 60000);
  },
  async 'disconnect'(body) {
    return rpc('DisconnectInfoByName', { Name: String(body.name || '').trim() });
  },
  async 'remove'(body) {
    return rpc('RemoveInfoByName', { Name: String(body.name || '').trim() });
  },
  async 'reconnect'(body) {
    return rpc('ReconnectInfoByName', { Name: String(body.name || '').trim() }, 60000);
  },
  async 'block'(body) {
    const key = String(body.publicKey || '').trim();
    if (!/^[0-9a-fA-F]{64}$/.test(key)) throw new Error('设备公钥需为 64 位十六进制');
    return rpc('SetPeerBlock', {
      public_key: key,
      label: String(body.label || '').trim(),
      remove: !!body.remove,
      temporary: !!body.temporary,
    });
  },
  async 'set-forward'(body) {
    const ports = String(body.ports || '')
      .split(/[\s,，]+/)
      .filter(Boolean);
    if (ports.length === 0) throw new Error('请填写至少一个端口');
    const protoName = String(body.proto || 'tcp').toLowerCase();
    if (protoName !== 'tcp' && protoName !== 'udp') throw new Error('协议需为 tcp 或 udp');
    return rpc('SetNewForward', {
      IP: String(body.ip || '').trim(),
      Proto: protoName,
      Ports: ports,
      Notice: String(body.notice || '').trim(),
    });
  },
  async 'stop-forward'(body) {
    return rpc('StopOnForwardServer', {
      InfoName: String(body.infoName || '').trim(),
      ForwardName: String(body.forwardName || '').trim(),
    });
  },
  async 'delete-forward'(body) {
    return rpc('DeleteForward', { ForwardName: [String(body.forwardName || '').trim()] });
  },
  async 'open-forward'(body) {
    return rpc('OpenForward', {
      TargetName: String(body.targetName || '').trim(),
      ForwardName: String(body.forwardName || '').trim(),
      ListenAddr: String(body.listenAddr || '').trim(),
    });
  },
  async 'set-discovery'(body) {
    return rpc('SetDiscoveryPreferences', { PreferIPv6: !!body.preferIPv6 });
  },
  async 'set-blocked-addresses'(body) {
    const addresses = Array.isArray(body.addresses) ? body.addresses : [];
    return rpc('SetForwardBlockedAddresses', { Addresses: addresses });
  },
  async 'get-permissions'(body) {
    return rpc('GetPeerPermissions', { PublicKey: String(body.publicKey || '').trim() });
  },
};

// ---------------------------------------------------------------------------
// HTTP 服务
// ---------------------------------------------------------------------------

function sendJson(res, status, payload) {
  const data = Buffer.from(JSON.stringify(payload));
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': data.length,
    'Cache-Control': 'no-store',
  });
  res.end(data);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => {
      size += c.length;
      if (size > 256 * 1024) {
        reject(new Error('请求体过大'));
        req.destroy();
      } else {
        chunks.push(c);
      }
    });
    req.on('end', () => {
      if (chunks.length === 0) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch (_) {
        reject(new Error('请求体不是合法 JSON'));
      }
    });
    req.on('error', reject);
  });
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://${LISTEN_HOST}:${LISTEN_PORT}`);
    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      const html = fs.readFileSync(path.join(__dirname, 'public', 'index.html'));
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Length': html.length,
        'Cache-Control': 'no-store',
      });
      res.end(html);
      return;
    }
    if (req.method === 'GET' && url.pathname === '/api/overview') {
      sendJson(res, 200, { ok: true, data: await overview() });
      return;
    }
    if (req.method === 'POST' && url.pathname.startsWith('/api/action/')) {
      const name = url.pathname.slice('/api/action/'.length);
      const handler = actions[name];
      if (!handler) return sendJson(res, 404, { ok: false, error: `未知操作: ${name}` });
      const body = await readBody(req);
      const result = await handler(body);
      if (result && result.Success === false) {
        return sendJson(res, 200, { ok: false, error: result.Message || '核心拒绝了操作' });
      }
      sendJson(res, 200, { ok: true, data: result });
      return;
    }
    sendJson(res, 404, { ok: false, error: 'not found' });
  } catch (err) {
    sendJson(res, 200, { ok: false, error: err.message || String(err) });
  }
});

if (require.main === module) {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log('用法: node server.js [--data-dir <Gullix 数据目录>]');
    console.log('环境变量: GULLIX_CONSOLE_PORT (默认 8787), GULLIX_DATA_DIR');
    process.exit(0);
  }
  server.listen(LISTEN_PORT, LISTEN_HOST, () => {
    console.log(`Gullix Web 控制台已启动: http://${LISTEN_HOST}:${LISTEN_PORT}`);
    console.log(`数据目录: ${DATA_DIR}`);
  });
}

module.exports = { server, overview, actions, DATA_DIR };
