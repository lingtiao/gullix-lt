#!/usr/bin/env node
'use strict';

/**
 * Gullix 自建激活/好友服务（兼容 account.Client 的本机/服务器实现）
 *
 * 监听 127.0.0.1:8788（生产环境由 Nginx HTTPS 反向代理）。
 *
 * 已有设备激活协议：
 *   POST /api/device/challenge        {key, publicKey} 或 {token, publicKey}
 *   POST /api/device/activate         {key, publicKey, name, challengeId, signature}
 *   POST /api/device/validate         {token, publicKey, name, challengeId, signature}
 *   POST /api/device/unbind           {token, publicKey, challengeId, signature}
 *   POST /api/device/account-peers    {token, publicKey, challengeId, signature}
 *
 * 好友发现与信任请求（设计见 docs/FRIEND_TRUST_DESIGN.md）：
 *   POST /api/friend/request          {targetKey}
 *   POST /api/friend/requests
 *   POST /api/friend/respond          {requestId, accept}
 *   POST /api/friend/list
 *   POST /api/friend/remove           {friendId}
 *   POST /api/friend/devices          {friendId}
 *   POST /api/share/create            {expiresInSeconds?, singleUse?}
 *   POST /api/share/list
 *   POST /api/share/revoke            {shareId}
 *   POST /api/share/join              {code}
 *   POST /api/trust/request           {targetPublicKey, note?}
 *   POST /api/trust/pending
 *   POST /api/trust/respond           {requestId, decision}
 *   POST /api/trust/outgoing
 *   POST /api/trust/cancel            {requestId}
 *
 * 除 challenge 外的接口都需要设备证明：
 *   {token, publicKey, challengeId, signature}
 * signature = Ed25519(devicePrivateKey, challenge 字符串字节) 的 hex。
 */

const fs = require('fs');
const path = require('path');
const http = require('http');
const crypto = require('crypto');

const HOST = '127.0.0.1';
const PORT = Number(process.env.GULLIX_ACTIVATION_PORT || 8788);
const STATE_FILE = process.env.GULLIX_ACTIVATION_STATE || path.join(__dirname, 'state.json');
const CHALLENGE_TTL_MS = 2 * 60 * 1000;
const FRIEND_REQUEST_TTL_MS = 7 * 24 * 3600 * 1000;
const TRUST_REQUEST_TTL_MS = 7 * 24 * 3600 * 1000;
const SHARE_DEFAULT_TTL_MS = 7 * 24 * 3600 * 1000;

const ED25519_SPKI_PREFIX = Buffer.from('302a300506032b6570032100', 'hex');

let state = loadState();
const challenges = new Map(); // id -> {challenge, publicKey, key?, token?, expires}

function loadState() {
  let raw = {};
  try {
    raw = JSON.parse(fs.readFileSync(STATE_FILE, 'utf8'));
  } catch (_) {
    raw = {};
  }
  return {
    devices: raw.devices || {}, // token -> {publicKey, name, username, activatedAt, accountKey, lastSeenAt, status}
    friendRequests: raw.friendRequests || [],
    friendships: raw.friendships || [],
    shareCodes: raw.shareCodes || {},
    trustRequests: raw.trustRequests || [],
    blocks: raw.blocks || [],
  };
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
  return isHex(String(s || '').toLowerCase(), 64);
}

function validKey(s) {
  return typeof s === 'string' && s.length === 68 && s.startsWith('GX1-') && isHex(s.slice(4), 64);
}

function verifySignature(publicKeyHex, challenge, signatureHex) {
  try {
    publicKeyHex = String(publicKeyHex || '').toLowerCase();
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

function nowIso() {
  return new Date().toISOString();
}

function statusOf(device) {
  return {
    name: device.name,
    username: device.username,
    publicKey: device.publicKey,
    activatedAt: device.activatedAt,
  };
}

function accountId(accountKey) {
  return crypto.createHash('sha256').update(accountKey).digest('hex').slice(0, 24);
}

function usernameOf(accountKey) {
  const device = Object.values(state.devices).find((d) => d.accountKey === accountKey);
  return device ? device.username : `self-${accountKey.slice(4, 12)}`;
}

function devicesOfAccount(accountKey) {
  return Object.values(state.devices)
    .filter((d) => d.accountKey === accountKey && d.status !== 'revoked')
    .map((d) => ({
      name: d.name,
      publicKey: d.publicKey,
      lastSeenAt: d.lastSeenAt || null,
    }));
}

function accountExists(accountKey) {
  return Object.values(state.devices).some((d) => d.accountKey === accountKey && d.status !== 'revoked');
}

function friendshipBetween(a, b) {
  return state.friendships.find(
    (f) => (f.accountA === a && f.accountB === b) || (f.accountA === b && f.accountB === a),
  );
}

function friendshipById(id) {
  return state.friendships.find((f) => f.id === id);
}

function otherAccount(friendship, own) {
  return friendship.accountA === own ? friendship.accountB : friendship.accountA;
}

function publicDevice(device) {
  return {
    name: device.name,
    publicKey: device.publicKey,
    username: device.username,
    lastSeenAt: device.lastSeenAt || null,
  };
}

function publicFriend(f, own) {
  const other = otherAccount(f, own);
  return {
    friendId: f.id,
    accountId: accountId(other),
    username: usernameOf(other),
    createdAt: f.createdAt,
    source: f.source,
  };
}

function publicFriendRequest(r, ownAccount, direction) {
  const other = direction === 'incoming' ? r.fromAccountId : r.toAccountId;
  // find account key by id for username/device info
  const accountKey = findAccountKeyById(other);
  return {
    requestId: r.id,
    direction,
    accountId: other,
    username: accountKey ? usernameOf(accountKey) : '',
    fromDevicePublicKey: r.fromDevicePublicKey,
    fromDeviceName: r.fromDeviceName || '',
    createdAt: r.createdAt,
    expiresAt: r.expiresAt,
    status: r.status,
  };
}

function findAccountKeyById(id) {
  for (const d of Object.values(state.devices)) {
    if (accountId(d.accountKey) === id) return d.accountKey;
  }
  return null;
}

function expireFriendRequests() {
  const now = Date.now();
  for (const r of state.friendRequests) {
    if (r.status === 'pending' && Date.parse(r.expiresAt) <= now) r.status = 'expired';
  }
}

function expireTrustRequests() {
  const now = Date.now();
  for (const r of state.trustRequests) {
    if (r.status === 'pending' && Date.parse(r.expiresAt) <= now) r.status = 'expired';
  }
}

function deviceBlocked(blockerPublicKey, blockedPublicKey) {
  const now = Date.now();
  return state.blocks.some(
    (b) =>
      b.blockerPublicKey === blockerPublicKey &&
      b.blockedPublicKey === blockedPublicKey &&
      (!b.until || Date.parse(b.until) > now),
  );
}

function isBlockedBetween(pubA, pubB) {
  return deviceBlocked(pubA, pubB) || deviceBlocked(pubB, pubA);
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

/** Validate device proof and return {token, device}. Consumes the challenge. */
function authenticate(body) {
  const token = String(body.token || '');
  const publicKey = String(body.publicKey || '').toLowerCase();
  const device = state.devices[token];
  if (!device || device.status === 'revoked' || device.publicKey !== publicKey) {
    return { error: '设备激活凭据无效，请重新导入激活 Key', code: 401 };
  }
  const ch = takeChallenge(String(body.challengeId || ''), { publicKey, token });
  if (!ch) return { error: '设备校验挑战无效或已过期', code: 400 };
  if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
    return { error: '设备签名校验失败', code: 400 };
  }
  device.lastSeenAt = nowIso();
  saveState();
  return { token, device };
}

function requireFriend(ownAccount, friendId) {
  const f = friendshipById(String(friendId || ''));
  if (!f || (f.accountA !== ownAccount && f.accountB !== ownAccount)) return null;
  return f;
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

  // ---------------- 设备激活（兼容 account.Client） ----------------

  if (url.pathname === '/api/device/challenge') {
    const publicKey = String(body.publicKey || '').toLowerCase();
    if (!validPublicKey(publicKey)) return fail(res, '设备公钥无效');
    if (body.key !== undefined) {
      if (!validKey(body.key)) return fail(res, '激活 Key 格式无效');
      return send(res, 200, newChallenge({ publicKey, key: body.key }));
    }
    if (body.token !== undefined) {
      const device = state.devices[body.token];
      if (!device || device.publicKey !== publicKey || device.status === 'revoked') {
        return fail(res, '设备激活凭据无效，请重新导入激活 Key', 401);
      }
      return send(res, 200, newChallenge({ publicKey, token: body.token }));
    }
    return fail(res, '缺少激活 Key 或设备凭据');
  }

  if (url.pathname === '/api/device/activate') {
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
    // Revoked records are audit history only; a device that unbound can be
    // activated again with the same Key or a different Key.
    let existingToken = null;
    for (const [token, device] of Object.entries(state.devices)) {
      if (device.publicKey === publicKey && device.status !== 'revoked') {
        existingToken = token;
      }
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
      activatedAt: nowIso(),
      accountKey: key,
      lastSeenAt: nowIso(),
      status: 'active',
    };
    state.devices[token] = device;
    saveState();
    return send(res, 200, { ...statusOf(device), token });
  }

  if (url.pathname === '/api/device/validate') {
    const token = String(body.token || '');
    const publicKey = String(body.publicKey || '').toLowerCase();
    const device = state.devices[token];
    if (!device || device.publicKey !== publicKey || device.status === 'revoked') {
      return fail(res, '设备激活凭据无效，请重新导入激活 Key', 401);
    }
    const ch = takeChallenge(String(body.challengeId || ''), { publicKey, token });
    if (!ch) return fail(res, '设备校验挑战无效或已过期');
    if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
      return fail(res, '设备签名校验失败');
    }
    if (body.name && body.name !== device.name) device.name = String(body.name);
    device.lastSeenAt = nowIso();
    saveState();
    return send(res, 200, statusOf(device));
  }

  if (url.pathname === '/api/device/unbind') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const publicKey = auth.device.publicKey;
    const revokedAt = nowIso();
    for (const device of Object.values(state.devices)) {
      if (device.publicKey === publicKey && device.status !== 'revoked') {
        device.status = 'revoked';
        device.revokedAt = revokedAt;
      }
    }
    for (const request of state.trustRequests) {
      if (
        request.status === 'pending' &&
        (request.fromDeviceKey === publicKey || request.toDeviceKey === publicKey)
      ) {
        request.status = 'canceled';
        request.respondedAt = revokedAt;
        request.cancelReason = 'device_unbound';
      }
    }
    saveState();
    return send(res, 200, { success: true, status: 'unbound' });
  }

  if (url.pathname === '/api/device/account-peers') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const { device } = auth;
    const peers = {};
    for (const other of Object.values(state.devices)) {
      if (
        other.publicKey !== device.publicKey &&
        other.accountKey === device.accountKey &&
        other.status !== 'revoked'
      ) {
        peers[other.publicKey] = other.name;
      }
    }
    return send(res, 200, peers);
  }

  // ---------------- 好友 ----------------

  if (url.pathname === '/api/friend/request') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const { device } = auth;
    const own = device.accountKey;
    const targetKey = String(body.targetKey || '').trim();
    if (!validKey(targetKey)) return fail(res, '对方激活 Key 格式无效');
    if (targetKey === own) return fail(res, '不能添加自己的账号为好友');
    if (!accountExists(targetKey)) return fail(res, '未找到该激活 Key 对应的账号', 404);
    expireFriendRequests();
    const existing = friendshipBetween(own, targetKey);
    if (existing) return send(res, 200, { status: 'already_friends', friendId: existing.id });
    const ownId = accountId(own);
    const targetId = accountId(targetKey);
    // 对方已向我发出申请：直接成为好友
    const reverse = state.friendRequests.find(
      (r) =>
        r.status === 'pending' &&
        r.fromAccountId === targetId &&
        r.toAccountId === ownId &&
        Date.parse(r.expiresAt) > Date.now(),
    );
    if (reverse) {
      reverse.status = 'accepted';
      reverse.respondedAt = nowIso();
      const friendship = {
        id: crypto.randomBytes(12).toString('hex'),
        accountA: own,
        accountB: targetKey,
        createdAt: nowIso(),
        source: 'key_request',
      };
      state.friendships.push(friendship);
      saveState();
      return send(res, 200, { requestId: reverse.id, status: 'accepted', friend: publicFriend(friendship, own) });
    }
    const pending = state.friendRequests.find(
      (r) => r.status === 'pending' && r.fromAccountId === ownId && r.toAccountId === targetId && Date.parse(r.expiresAt) > Date.now(),
    );
    if (pending) return send(res, 200, { requestId: pending.id, status: 'pending', expiresAt: pending.expiresAt });
    const request = {
      id: crypto.randomBytes(12).toString('hex'),
      fromAccountId: ownId,
      toAccountId: targetId,
      fromDevicePublicKey: device.publicKey,
      fromDeviceName: device.name,
      status: 'pending',
      createdAt: nowIso(),
      expiresAt: new Date(Date.now() + FRIEND_REQUEST_TTL_MS).toISOString(),
    };
    state.friendRequests.push(request);
    saveState();
    return send(res, 200, { requestId: request.id, status: 'pending', expiresAt: request.expiresAt });
  }

  if (url.pathname === '/api/friend/requests') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    expireFriendRequests();
    const ownId = accountId(auth.device.accountKey);
    const incoming = state.friendRequests
      .filter((r) => r.toAccountId === ownId)
      .map((r) => publicFriendRequest(r, ownId, 'incoming'));
    const outgoing = state.friendRequests
      .filter((r) => r.fromAccountId === ownId)
      .map((r) => publicFriendRequest(r, ownId, 'outgoing'));
    return send(res, 200, { incoming, outgoing });
  }

  if (url.pathname === '/api/friend/respond') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const { device } = auth;
    const own = device.accountKey;
    expireFriendRequests();
    const request = state.friendRequests.find((r) => r.id === String(body.requestId || ''));
    if (!request || request.toAccountId !== accountId(own)) return fail(res, '好友申请不存在', 404);
    if (request.status !== 'pending') return fail(res, `好友申请状态为 ${request.status}`);
    if (body.accept === true) {
      request.status = 'accepted';
      request.respondedAt = nowIso();
      const otherKey = findAccountKeyById(request.fromAccountId);
      if (!otherKey) return fail(res, '申请人账号不存在');
      let friendship = friendshipBetween(own, otherKey);
      if (!friendship) {
        friendship = {
          id: crypto.randomBytes(12).toString('hex'),
          accountA: own,
          accountB: otherKey,
          createdAt: nowIso(),
          source: 'key_request',
        };
        state.friendships.push(friendship);
      }
      saveState();
      return send(res, 200, { status: 'accepted', friend: publicFriend(friendship, own) });
    }
    request.status = 'rejected';
    request.respondedAt = nowIso();
    saveState();
    return send(res, 200, { status: 'rejected' });
  }

  if (url.pathname === '/api/friend/list') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const own = auth.device.accountKey;
    const friends = state.friendships
      .filter((f) => f.accountA === own || f.accountB === own)
      .map((f) => publicFriend(f, own));
    return send(res, 200, { friends });
  }

  if (url.pathname === '/api/friend/remove') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const f = requireFriend(auth.device.accountKey, body.friendId);
    if (!f) return fail(res, '好友关系不存在', 404);
    state.friendships = state.friendships.filter((x) => x.id !== f.id);
    saveState();
    return send(res, 200, { success: true });
  }

  if (url.pathname === '/api/friend/devices') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const f = requireFriend(auth.device.accountKey, body.friendId);
    if (!f) return fail(res, '好友关系不存在', 404);
    const other = otherAccount(f, auth.device.accountKey);
    return send(res, 200, {
      friendId: f.id,
      username: usernameOf(other),
      devices: devicesOfAccount(other),
    });
  }

  // ---------------- 分享码 ----------------

  if (url.pathname === '/api/share/create') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const ttlSeconds = Number(body.expiresInSeconds || 7 * 24 * 3600);
    if (!Number.isFinite(ttlSeconds) || ttlSeconds < 60 || ttlSeconds > 365 * 24 * 3600) {
      return fail(res, '有效期需在 60 秒到 365 天之间');
    }
    const raw = 'GS1-' + crypto.randomBytes(16).toString('hex');
    const id = crypto.randomBytes(12).toString('hex');
    const share = {
      id,
      accountKey: auth.device.accountKey,
      codeHash: crypto.createHash('sha256').update(raw).digest('hex'),
      codePrefix: raw.slice(0, 10),
      createdAt: nowIso(),
      expiresAt: new Date(Date.now() + ttlSeconds * 1000).toISOString(),
      singleUse: body.singleUse === true,
      usedCount: 0,
      revokedAt: null,
    };
    state.shareCodes[id] = share;
    saveState();
    return send(res, 200, {
      shareId: id,
      code: raw,
      expiresAt: share.expiresAt,
      singleUse: share.singleUse,
    });
  }

  if (url.pathname === '/api/share/list') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const shares = Object.values(state.shareCodes)
      .filter((s) => s.accountKey === auth.device.accountKey)
      .map((s) => ({
        shareId: s.id,
        codePrefix: s.codePrefix,
        createdAt: s.createdAt,
        expiresAt: s.expiresAt,
        singleUse: s.singleUse,
        usedCount: s.usedCount,
        revoked: !!s.revokedAt,
        expired: Date.parse(s.expiresAt) <= Date.now(),
      }));
    return send(res, 200, { shares });
  }

  if (url.pathname === '/api/share/revoke') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const share = state.shareCodes[String(body.shareId || '')];
    if (!share || share.accountKey !== auth.device.accountKey) return fail(res, '分享码不存在', 404);
    share.revokedAt = nowIso();
    saveState();
    return send(res, 200, { success: true });
  }

  if (url.pathname === '/api/share/join') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const own = auth.device.accountKey;
    const code = String(body.code || '').trim();
    const hash = crypto.createHash('sha256').update(code).digest('hex');
    const share = Object.values(state.shareCodes).find((s) => s.codeHash === hash);
    if (!share) return fail(res, '分享码无效', 404);
    if (share.revokedAt) return fail(res, '分享码已撤销');
    if (Date.parse(share.expiresAt) <= Date.now()) return fail(res, '分享码已过期');
    if (share.singleUse && share.usedCount >= 1) return fail(res, '分享码已被使用');
    if (share.accountKey === own) return fail(res, '不能加入自己的分享');
    let friendship = friendshipBetween(own, share.accountKey);
    if (!friendship) {
      friendship = {
        id: crypto.randomBytes(12).toString('hex'),
        accountA: share.accountKey,
        accountB: own,
        createdAt: nowIso(),
        source: 'share_code',
      };
      state.friendships.push(friendship);
    }
    share.usedCount += 1;
    saveState();
    return send(res, 200, { friend: publicFriend(friendship, own) });
  }

  // ---------------- 信任请求 ----------------

  if (url.pathname === '/api/trust/request') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const { device } = auth;
    const targetKey = String(body.targetPublicKey || '').toLowerCase();
    if (!validPublicKey(targetKey)) return fail(res, '目标设备公钥无效');
    if (targetKey === device.publicKey) return fail(res, '不能信任自己');
    const targetDevice = Object.values(state.devices).find(
      (d) => d.publicKey === targetKey && d.status !== 'revoked',
    );
    if (!targetDevice) return fail(res, '目标设备不存在', 404);
    if (targetDevice.accountKey === device.accountKey) {
      return fail(res, '同账号设备已自动互信，无需发起请求');
    }
    const f = friendshipBetween(device.accountKey, targetDevice.accountKey);
    if (!f) return fail(res, '只能信任好友账号下的设备', 403);
    if (isBlockedBetween(device.publicKey, targetKey)) {
      return fail(res, '设备已被屏蔽', 403);
    }
    expireTrustRequests();
    const existing = state.trustRequests.find(
      (r) =>
        r.fromDeviceKey === device.publicKey &&
        r.toDeviceKey === targetKey &&
        r.status === 'pending' &&
        Date.parse(r.expiresAt) > Date.now(),
    );
    if (existing) {
      if (body.note !== undefined) existing.note = String(body.note || '').slice(0, 200);
      saveState();
      return send(res, 200, { requestId: existing.id, status: 'pending', expiresAt: existing.expiresAt });
    }
    const request = {
      id: crypto.randomBytes(12).toString('hex'),
      fromDeviceKey: device.publicKey,
      fromDeviceName: device.name,
      fromAccountKey: device.accountKey,
      toDeviceKey: targetKey,
      toAccountKey: targetDevice.accountKey,
      note: String(body.note || '').slice(0, 200),
      status: 'pending',
      createdAt: nowIso(),
      expiresAt: new Date(Date.now() + TRUST_REQUEST_TTL_MS).toISOString(),
      respondedAt: null,
    };
    state.trustRequests.push(request);
    saveState();
    return send(res, 200, { requestId: request.id, status: 'pending', expiresAt: request.expiresAt });
  }

  if (url.pathname === '/api/trust/pending') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    expireTrustRequests();
    const pending = state.trustRequests
      .filter((r) => r.toDeviceKey === auth.device.publicKey && r.status === 'pending')
      .map((r) => ({
        requestId: r.id,
        fromDeviceKey: r.fromDeviceKey,
        fromDeviceName: r.fromDeviceName,
        fromUsername: usernameOf(r.fromAccountKey),
        note: r.note,
        createdAt: r.createdAt,
        expiresAt: r.expiresAt,
      }));
    return send(res, 200, { pending });
  }

  if (url.pathname === '/api/trust/outgoing') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    expireTrustRequests();
    const outgoing = state.trustRequests
      .filter((r) => r.fromDeviceKey === auth.device.publicKey)
      .map((r) => ({
        requestId: r.id,
        toDeviceKey: r.toDeviceKey,
        toDeviceName: (Object.values(state.devices).find((d) => d.publicKey === r.toDeviceKey) || {}).name || '',
        note: r.note,
        status: r.status,
        createdAt: r.createdAt,
        expiresAt: r.expiresAt,
        respondedAt: r.respondedAt,
      }));
    return send(res, 200, { outgoing });
  }

  if (url.pathname === '/api/trust/respond') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const { device } = auth;
    expireTrustRequests();
    const request = state.trustRequests.find((r) => r.id === String(body.requestId || ''));
    if (!request || request.toDeviceKey !== device.publicKey) return fail(res, '信任请求不存在', 404);
    if (request.status !== 'pending') return fail(res, `信任请求状态为 ${request.status}`);
    const decision = String(body.decision || '');
    if (!['accept', 'accept_once', 'reject', 'decline_5m', 'block'].includes(decision)) {
      return fail(res, '未知处理动作');
    }
    if (['accept', 'accept_once'].includes(decision) && isBlockedBetween(request.fromDeviceKey, device.publicKey)) {
      return fail(res, '设备已被屏蔽', 403);
    }
    const statusMap = {
      accept: 'accepted',
      accept_once: 'accepted_once',
      reject: 'rejected',
      decline_5m: 'rejected',
      block: 'blocked',
    };
    request.status = statusMap[decision];
    request.decision = decision;
    request.respondedAt = nowIso();
    if (decision === 'block') {
      state.blocks.push({
        blockerPublicKey: device.publicKey,
        blockedPublicKey: request.fromDeviceKey,
        until: null,
        createdAt: nowIso(),
      });
    } else if (decision === 'decline_5m') {
      state.blocks.push({
        blockerPublicKey: device.publicKey,
        blockedPublicKey: request.fromDeviceKey,
        until: new Date(Date.now() + 5 * 60 * 1000).toISOString(),
        createdAt: nowIso(),
      });
    }
    saveState();
    return send(res, 200, { status: request.status, decision });
  }

  if (url.pathname === '/api/trust/cancel') {
    const auth = authenticate(body);
    if (auth.error) return fail(res, auth.error, auth.code);
    const request = state.trustRequests.find((r) => r.id === String(body.requestId || ''));
    if (!request || request.fromDeviceKey !== auth.device.publicKey) return fail(res, '信任请求不存在', 404);
    if (request.status !== 'pending') return fail(res, `信任请求状态为 ${request.status}`);
    request.status = 'canceled';
    request.respondedAt = nowIso();
    saveState();
    return send(res, 200, { status: 'canceled' });
  }

  return fail(res, 'not found', 404);
}

const server = http.createServer((req, res) => {
  handle(req, res).catch((e) => fail(res, e.message || String(e), 500));
});

if (require.main === module) {
  server.listen(PORT, HOST, () => {
    console.log(`Gullix 自建激活服务已启动: http://${HOST}:${PORT}`);
    console.log(`状态文件: ${STATE_FILE}`);
  });
  setInterval(() => {
    const now = Date.now();
    for (const [id, c] of challenges) if (c.expires < now) challenges.delete(id);
  }, 60000).unref();
}

module.exports = { server };
