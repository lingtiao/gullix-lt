#!/usr/bin/env node
'use strict';

/**
 * Gullix 自建设备激活服务（兼容 account.Client 的本机最小实现）
 *
 * 只监听 127.0.0.1:8788，供本机客户端通过
 *   GULLIX_PORTAL_URL=http://127.0.0.1:8788
 * 完成设备激活、状态校验与同账号设备列表。
 *
 * 协议（与 gullix-source/Gullix-core-main/account/client.go 对齐）：
 *   POST /api/device/challenge        {key, publicKey} 或 {token, publicKey}
 *   POST /api/device/activate         {key, publicKey, name, challengeId, signature}
 *   POST /api/device/validate         {token, publicKey, name, challengeId, signature}
 *   POST /api/device/account-peers    {token, publicKey, challengeId, signature}
 *
 * 任意形如 GX1-<64 hex> 的 Key 都可用；同一 Key 激活的设备属于同一账号。
 */

const fs = require('fs');
const path = require('path');
const http = require('http');
const crypto = require('crypto');

const HOST = '127.0.0.1';
const PORT = Number(process.env.GULLIX_ACTIVATION_PORT || 8788);
const STATE_FILE = process.env.GULLIX_ACTIVATION_STATE || path.join(__dirname, 'state.json');
const CHALLENGE_TTL_MS = 2 * 60 * 1000;

const ED25519_SPKI_PREFIX = Buffer.from('302a300506032b6570032100', 'hex');

let state = loadState();
const challenges = new Map(); // id -> {challenge, publicKey, key?, token?, expires}

function loadState() {
  try {
    const raw = JSON.parse(fs.readFileSync(STATE_FILE, 'utf8'));
    return {
      devices: raw.devices || {}, // token -> {publicKey, name, username, activatedAt, accountKey}
    };
  } catch (_) {
    return { devices: {} };
  }
}

function saveState() {
  const tmp = STATE_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(state, null, 2), { mode: 0o600 });
  fs.renameSync(tmp, STATE_FILE);
}

function isHex(s, len) {
  return typeof s === 'string' && s.length === len && /^[0-9a-f]+$/.test(s);
}

function validPublicKey(s) {
  return isHex(s, 64) || isHex((s || '').toLowerCase(), 64);
}

function validKey(s) {
  return typeof s === 'string' && s.length === 68 && s.startsWith('GX1-') && isHex(s.slice(4), 64);
}

function verifySignature(publicKeyHex, challenge, signatureHex) {
  try {
    if (!validPublicKey(publicKeyHex) || !isHex(signatureHex, 128)) return false;
    const key = crypto.createPublicKey({
      key: Buffer.concat([ED25519_SPKI_PREFIX, Buffer.from(publicKeyHex, 'hex')]),
      format: 'der',
      type: 'spki',
    });
    return crypto.verify(null, Buffer.from(challenge, 'utf8'), key, Buffer.from(signatureHex, 'hex'));
  } catch (_) {
    return false;
  }
}

function newChallenge(binding) {
  const id = crypto.randomBytes(16).toString('hex');
  const challenge = crypto.randomBytes(32).toString('hex');
  challenges.set(id, { ...binding, challenge, expires: Date.now() + CHALLENGE_TTL_MS });
  return { challengeId: id, challenge };
}

function takeChallenge(id, binding) {
  const c = challenges.get(id);
  if (!c) return null;
  challenges.delete(id);
  if (c.expires < Date.now()) return null;
  for (const [k, v] of Object.entries(binding)) {
    if (c[k] !== v) return null;
  }
  return c;
}

function statusOf(device) {
  return {
    name: device.name,
    username: device.username,
    publicKey: device.publicKey,
    activatedAt: device.activatedAt,
  };
}

function send(res, code, payload) {
  const data = Buffer.from(JSON.stringify(payload));
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': data.length,
    'Cache-Control': 'no-store',
  });
  res.end(data);
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => {
      size += c.length;
      if (size > 64 * 1024) {
        reject(new Error('请求体过大'));
        req.destroy();
      } else {
        chunks.push(c);
      }
    });
    req.on('end', () => {
      try {
        resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {});
      } catch (_) {
        reject(new Error('请求体不是合法 JSON'));
      }
    });
    req.on('error', reject);
  });
}

function fail(res, message, code = 400) {
  send(res, code, { error: message });
}

async function handle(req, res) {
  if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
  const url = new URL(req.url, `http://${HOST}:${PORT}`);
  let body;
  try {
    body = await readJson(req);
  } catch (e) {
    return fail(res, e.message);
  }

  switch (url.pathname) {
    case '/api/device/challenge': {
      const publicKey = String(body.publicKey || '').toLowerCase();
      if (!validPublicKey(publicKey)) return fail(res, '设备公钥无效');
      if (body.key !== undefined) {
        if (!validKey(body.key)) return fail(res, '激活 Key 格式无效');
        return send(res, 200, newChallenge({ publicKey, key: body.key }));
      }
      if (body.token !== undefined) {
        const device = state.devices[body.token];
        if (!device || device.publicKey !== publicKey) {
          return fail(res, '设备激活凭据无效，请重新导入激活 Key', 401);
        }
        return send(res, 200, newChallenge({ publicKey, token: body.token }));
      }
      return fail(res, '缺少激活 Key 或设备凭据');
    }

    case '/api/device/activate': {
      const key = String(body.key || '');
      const publicKey = String(body.publicKey || '').toLowerCase();
      const name = String(body.name || '').trim();
      if (!validKey(key)) return fail(res, '激活 Key 格式无效');
      if (!validPublicKey(publicKey)) return fail(res, '设备公钥无效');
      if (!name) return fail(res, '设备名称无效');
      const ch = takeChallenge(String(body.challengeId || ''), { publicKey, key });
      if (!ch) return fail(res, '激活挑战无效或已过期');
      if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
        return fail(res, '设备签名校验失败');
      }
      let existingToken = null;
      for (const [token, device] of Object.entries(state.devices)) {
        if (device.publicKey === publicKey) existingToken = token;
      }
      if (existingToken && state.devices[existingToken].accountKey !== key) {
        return fail(res, '该设备已绑定到其他激活 Key', 409);
      }
      const token = existingToken || crypto.randomBytes(32).toString('hex');
      const username = `self-${key.slice(4, 12)}`;
      const device = {
        publicKey,
        name,
        username,
        activatedAt: new Date().toISOString(),
        accountKey: key,
      };
      state.devices[token] = device;
      saveState();
      return send(res, 200, { ...statusOf(device), token });
    }

    case '/api/device/validate': {
      const token = String(body.token || '');
      const publicKey = String(body.publicKey || '').toLowerCase();
      const device = state.devices[token];
      if (!device || device.publicKey !== publicKey) {
        return fail(res, '设备激活凭据无效，请重新导入激活 Key', 401);
      }
      const ch = takeChallenge(String(body.challengeId || ''), { publicKey, token });
      if (!ch) return fail(res, '设备校验挑战无效或已过期');
      if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
        return fail(res, '设备签名校验失败');
      }
      if (body.name && body.name !== device.name) device.name = String(body.name);
      saveState();
      return send(res, 200, statusOf(device));
    }

    case '/api/device/account-peers': {
      const token = String(body.token || '');
      const publicKey = String(body.publicKey || '').toLowerCase();
      const device = state.devices[token];
      if (!device || device.publicKey !== publicKey) {
        return fail(res, '设备激活凭据无效，请重新导入激活 Key', 401);
      }
      const ch = takeChallenge(String(body.challengeId || ''), { publicKey, token });
      if (!ch) return fail(res, '设备校验挑战无效或已过期');
      if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
        return fail(res, '设备签名校验失败');
      }
      const peers = {};
      for (const other of Object.values(state.devices)) {
        if (other.publicKey !== publicKey && other.accountKey === device.accountKey) {
          peers[other.publicKey] = other.name;
        }
      }
      return send(res, 200, peers);
    }

    default:
      return fail(res, 'not found', 404);
  }
}

const server = http.createServer((req, res) => {
  handle(req, res).catch((e) => fail(res, e.message || String(e), 500));
});

if (require.main === module) {
  server.listen(PORT, HOST, () => {
    console.log(`Gullix 自建激活服务已启动: http://${HOST}:${PORT}`);
    console.log(`状态文件: ${STATE_FILE}`);
  });
  // 清理过期挑战
  setInterval(() => {
    const now = Date.now();
    for (const [id, c] of challenges) if (c.expires < now) challenges.delete(id);
  }, 60000).unref();
}

module.exports = { server };
