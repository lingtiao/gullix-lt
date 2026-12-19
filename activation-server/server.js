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
const net = require('net');

const HOST = '127.0.0.1';
const PORT = Number(process.env.GULLIX_ACTIVATION_PORT || 8788);
const STATE_FILE = process.env.GULLIX_ACTIVATION_STATE || path.join(__dirname, 'state.json');
const ADMIN_TOKEN_FILE = process.env.GULLIX_ADMIN_TOKEN_FILE || path.join(__dirname, 'admin-token');
const ADMIN_PAGE_FILE = path.join(__dirname, 'admin.html');
const CHALLENGE_TTL_MS = 2 * 60 * 1000;
const FRIEND_REQUEST_TTL_MS = 7 * 24 * 3600 * 1000;
const TRUST_REQUEST_TTL_MS = 7 * 24 * 3600 * 1000;
const SHARE_DEFAULT_TTL_MS = 7 * 24 * 3600 * 1000;
const AUDIT_LIMIT = 500;
const ADMIN_FAIL_LIMIT = Number(process.env.GULLIX_ADMIN_FAIL_LIMIT || 20);
const ADMIN_FAIL_WINDOW_MS = Number(process.env.GULLIX_ADMIN_FAIL_WINDOW_MS || 5 * 60 * 1000);
const PUBLIC_RATE_LIMIT = Number(process.env.GULLIX_PUBLIC_RATE_LIMIT || 300);
const PUBLIC_RATE_WINDOW_MS = Number(process.env.GULLIX_PUBLIC_RATE_WINDOW_MS || 60 * 1000);
// Default strict: only active keys already registered in state.keys may activate.
const ALLOW_UNREGISTERED_KEYS = parseBooleanEnv('GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS', false);
// Trust proxy headers only after explicit opt-in and only from trusted proxies.
const TRUST_PROXY = parseBooleanEnv('GULLIX_TRUST_PROXY', false);
const TRUSTED_PROXIES_RAW = process.env.GULLIX_TRUSTED_PROXIES && String(process.env.GULLIX_TRUSTED_PROXIES).trim()
  ? String(process.env.GULLIX_TRUSTED_PROXIES)
  : '127.0.0.1,::1';
const trustedProxyMatcher = buildTrustedProxyMatcher(TRUSTED_PROXIES_RAW);

const ED25519_SPKI_PREFIX = Buffer.from('302a300506032b6570032100', 'hex');

let state = loadState();
if (needsStateMigration(state)) migrateStateWithBackup(state);
const challenges = new Map(); // id -> {challenge, publicKey, keyHash?, token?, expires}
const adminToken = loadAdminToken();
const adminAuthFailures = new Map(); // ip -> {count, reset}
const publicRateBuckets = new Map(); // rate key -> {count, reset}

function loadState() {
  let raw = {};
  try {
    raw = JSON.parse(fs.readFileSync(STATE_FILE, 'utf8'));
  } catch (_) {
    raw = {};
  }
  return {
    schemaVersion: Number(raw.schemaVersion) || 1,
    devices: raw.devices || {}, // token -> {publicKey, name, username, activatedAt, accountKey, lastSeenAt, status}
    friendRequests: raw.friendRequests || [],
    friendships: raw.friendships || [],
    shareCodes: raw.shareCodes || {},
    trustRequests: raw.trustRequests || [],
    blocks: raw.blocks || [],
    keys: raw.keys || {}, // keyHash -> {hash, prefix, label, status, createdAt, revokedAt, legacy?}
    audit: Array.isArray(raw.audit) ? raw.audit.slice(-AUDIT_LIMIT) : [],
  };
}

function saveState() {
  ensureKeysForDevices();
  const tmp = STATE_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(state, null, 2), { mode: 0o600 });
  fs.renameSync(tmp, STATE_FILE);
}

function sha256Hex(value) {
  return crypto.createHash('sha256').update(String(value)).digest('hex');
}

function keyHashOf(key) {
  return sha256Hex(key);
}

function keyPrefixOf(key) {
  return String(key).slice(0, 12);
}

function publicKeyHashOf(publicKey) {
  return sha256Hex(String(publicKey || '').toLowerCase());
}

function registerLegacyKeyValue(target, key, createdAt) {
  if (!validKey(key)) return null;
  const hash = keyHashOf(key);
  if (!target.keys[hash]) {
    target.keys[hash] = {
      hash,
      prefix: keyPrefixOf(key),
      label: '',
      status: 'active',
      createdAt: createdAt || nowIso(),
      revokedAt: null,
      legacy: true,
    };
  }
  return hash;
}

function needsStateMigration(s) {
  if (!s || s.schemaVersion !== 2) return true;
  if (Object.values(s.devices).some((d) => validKey(d.accountKey))) return true;
  if (s.friendships.some((f) => validKey(f.accountA) || validKey(f.accountB))) return true;
  if (s.trustRequests.some((r) => validKey(r.fromAccountKey) || validKey(r.toAccountKey))) return true;
  if (Object.values(s.shareCodes).some((share) => validKey(share.accountKey))) return true;
  return false;
}

function migrateStateInPlace(s) {
  s.keys = s.keys || {};
  s.audit = Array.isArray(s.audit) ? s.audit.slice(-AUDIT_LIMIT) : [];
  const convertAccount = (key, createdAt) => {
    if (validKey(key)) return registerLegacyKeyValue(s, key, createdAt);
    return key;
  };
  for (const device of Object.values(s.devices)) {
    device.accountKey = convertAccount(device.accountKey, device.activatedAt);
    if (typeof device.accountKey === 'string' && !s.keys[device.accountKey]) {
      s.keys[device.accountKey] = {
        hash: device.accountKey,
        prefix: device.accountKey.slice(0, 12),
        label: '',
        status: 'active',
        createdAt: device.activatedAt || nowIso(),
        revokedAt: null,
        legacy: true,
      };
    }
  }
  for (const friendship of s.friendships) {
    friendship.accountA = convertAccount(friendship.accountA, friendship.createdAt);
    friendship.accountB = convertAccount(friendship.accountB, friendship.createdAt);
  }
  for (const request of s.trustRequests) {
    request.fromAccountKey = convertAccount(request.fromAccountKey, request.createdAt);
    request.toAccountKey = convertAccount(request.toAccountKey, request.createdAt);
  }
  for (const share of Object.values(s.shareCodes)) {
    share.accountKey = convertAccount(share.accountKey, share.createdAt);
  }
  s.schemaVersion = 2;
  return s;
}

function migrateStateWithBackup(s) {
  const existed = fs.existsSync(STATE_FILE);
  if (existed) {
    try {
      const stamp = new Date().toISOString().replace(/[:.]/g, '-');
      const backup = STATE_FILE + '.bak-migrate-v2-' + stamp;
      fs.copyFileSync(STATE_FILE, backup);
      try {
        fs.chmodSync(backup, 0o600);
      } catch (_) {}
    } catch (e) {
      throw new Error('状态迁移前备份失败，已取消迁移: ' + e.message);
    }
  }
  migrateStateInPlace(s);
  if (existed) saveState();
}

function activationKeyPolicyError(keyHash) {
  const record = state.keys[keyHash];
  if (record && record.status === 'revoked') {
    return { code: 403, error: '该激活 Key 已被吊销' };
  }
  if (!record && !ALLOW_UNREGISTERED_KEYS) {
    return { code: 403, error: '该激活 Key 未在管理员后台登记，无法激活' };
  }
  return null;
}

function ensureKeyRecordForActivation(key, createdAt) {
  const hash = keyHashOf(key);
  let record = state.keys[hash];
  if (!record) {
    record = {
      hash,
      prefix: keyPrefixOf(key),
      label: '',
      status: 'active',
      createdAt: createdAt || nowIso(),
      revokedAt: null,
    };
    state.keys[hash] = record;
  }
  return record;
}

function ensureKeysForDevices() {
  if (!state.keys) state.keys = {};
  for (const device of Object.values(state.devices)) {
    // Revoked records are audit history; never resurrect a key record that an
    // administrator explicitly deleted while cleaning up revoked devices.
    if (device.status === 'revoked') continue;
    if (typeof device.accountKey === 'string' && !state.keys[device.accountKey]) {
      state.keys[device.accountKey] = {
        hash: device.accountKey,
        prefix: device.accountKey.slice(0, 12),
        label: '',
        status: 'active',
        createdAt: device.activatedAt || nowIso(),
        revokedAt: null,
        legacy: true,
      };
    }
  }
}

function loadAdminToken() {
  const envValue = process.env.GULLIX_ADMIN_TOKEN;
  if (typeof envValue === 'string' && envValue.trim()) return envValue.trim();
  try {
    const value = fs.readFileSync(ADMIN_TOKEN_FILE, 'utf8').trim();
    return value || null;
  } catch (_) {
    return null;
  }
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
  // Stored accountKey values are sha256 hashes of activation keys. Slicing the
  // hash keeps legacy accountId() values byte-for-byte compatible.
  if (validKey(accountKey)) return keyHashOf(accountKey).slice(0, 24);
  return String(accountKey || '').slice(0, 24);
}

function usernameOf(accountKey) {
  const device = Object.values(state.devices).find((d) => d.accountKey === accountKey);
  if (device) return device.username;
  const suffix = String(accountKey || '').replace(/^GX1-/, '').slice(0, 8);
  return `self-${suffix}`;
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

function parseBooleanEnv(name, fallback) {
  const raw = process.env[name];
  if (raw === undefined || String(raw).trim() === '') return fallback;
  switch (String(raw).trim().toLowerCase()) {
    case '1':
    case 'true':
    case 'yes':
    case 'on':
      return true;
    case '0':
    case 'false':
    case 'no':
    case 'off':
      return false;
    default:
      return fallback;
  }
}

function normalizeIp(value) {
  let text = String(value || '').trim().toLowerCase();
  if (!text) return '';
  if (text.startsWith('[') && text.endsWith(']')) text = text.slice(1, -1);
  const zone = text.indexOf('%');
  if (zone >= 0) text = text.slice(0, zone);
  if (text.startsWith('::ffff:') && net.isIP(text.slice(7)) === 4) return text.slice(7);
  return text;
}

function buildTrustedProxyMatcher(raw) {
  const block = new net.BlockList();
  let count = 0;
  for (const part of String(raw || '').split(',')) {
    const token = part.trim();
    if (!token) continue;
    const slash = token.indexOf('/');
    try {
      if (slash >= 0) {
        const address = normalizeIp(token.slice(0, slash));
        const prefix = Number(token.slice(slash + 1).trim());
        const family = net.isIP(address);
        if (!family || !Number.isInteger(prefix) || prefix < 0 || prefix > (family === 4 ? 32 : 128)) continue;
        block.addSubnet(address, prefix, family === 4 ? 'ipv4' : 'ipv6');
        count += 1;
      } else {
        const address = normalizeIp(token);
        const family = net.isIP(address);
        if (!family) continue;
        block.addAddress(address, family === 4 ? 'ipv4' : 'ipv6');
        count += 1;
      }
    } catch (_) {
      /* ignore malformed trusted proxy entry */
    }
  }
  return { block, count };
}

function isTrustedProxy(ip) {
  const family = net.isIP(ip);
  if (!family || trustedProxyMatcher.count === 0) return false;
  try {
    return trustedProxyMatcher.block.check(ip, family === 4 ? 'ipv4' : 'ipv6');
  } catch (_) {
    return false;
  }
}

function headerString(req, name) {
  const value = req && req.headers ? req.headers[name] : undefined;
  return typeof value === 'string' ? value.trim() : '';
}

// Only trust proxy headers when explicitly enabled AND the direct peer is a
// trusted proxy. Prefer Nginx's X-Real-IP; otherwise use the last hop of
// X-Forwarded-For (appended by the trusted proxy), never a client-supplied
// leading value. Without trust-proxy enabled the socket peer is always used.
function clientIp(req) {
  const raw = req && req.socket && req.socket.remoteAddress ? req.socket.remoteAddress : '';
  const remote = normalizeIp(raw);
  if (!TRUST_PROXY || !isTrustedProxy(remote)) return remote;
  const realIp = normalizeIp(headerString(req, 'x-real-ip'));
  if (net.isIP(realIp)) return realIp;
  const forwarded = headerString(req, 'x-forwarded-for');
  if (forwarded) {
    const parts = forwarded.split(',').map((part) => normalizeIp(part)).filter(Boolean);
    if (parts.length) {
      const last = parts[parts.length - 1];
      if (net.isIP(last)) return last;
    }
  }
  return remote;
}

function appendAudit(action, target, result, detail, req) {
  if (!Array.isArray(state.audit)) state.audit = [];
  state.audit.push({
    time: nowIso(),
    action: String(action || ''),
    target: String(target || '').slice(0, 160),
    result: String(result || ''),
    detail: String(detail || '').slice(0, 200),
    ip: req ? clientIp(req) : '',
  });
  if (state.audit.length > AUDIT_LIMIT) {
    state.audit.splice(0, state.audit.length - AUDIT_LIMIT);
  }
}

function secureTokenEquals(provided, expected) {
  if (
    typeof provided !== 'string' ||
    typeof expected !== 'string' ||
    !provided ||
    !expected
  ) {
    return false;
  }
  const a = crypto.createHash('sha256').update(provided).digest();
  const b = crypto.createHash('sha256').update(expected).digest();
  return crypto.timingSafeEqual(a, b);
}

function bearerToken(req) {
  const header = req.headers && req.headers.authorization;
  if (typeof header !== 'string') return '';
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : '';
}

function adminAuthRateLimited(ip) {
  const entry = adminAuthFailures.get(ip);
  if (!entry) return false;
  if (entry.reset <= Date.now()) {
    adminAuthFailures.delete(ip);
    return false;
  }
  return entry.count >= ADMIN_FAIL_LIMIT;
}

function recordAdminAuthFailure(ip) {
  const now = Date.now();
  const entry = adminAuthFailures.get(ip);
  if (!entry || entry.reset <= now) {
    adminAuthFailures.set(ip, { count: 1, reset: now + ADMIN_FAIL_WINDOW_MS });
  } else {
    entry.count += 1;
  }
}

function requireAdmin(req, res) {
  if (!adminToken) {
    fail(res, '管理后台未启用：未配置管理令牌', 503);
    return false;
  }
  const ip = clientIp(req);
  if (adminAuthRateLimited(ip)) {
    fail(res, '管理认证尝试过于频繁，请稍后再试', 429);
    return false;
  }
  const token = bearerToken(req);
  if (!secureTokenEquals(token, adminToken)) {
    recordAdminAuthFailure(ip);
    appendAudit('admin.auth_failed', 'admin', 'denied', '无效或缺失的管理令牌', req);
    saveState();
    fail(res, '需要管理员认证', 401);
    return false;
  }
  return true;
}

function publicRateKey(req, body) {
  if (body && typeof body.token === 'string' && body.token) {
    return 'tok:' + sha256Hex(body.token);
  }
  if (body && typeof body.publicKey === 'string' && body.publicKey) {
    return 'pk:' + body.publicKey.toLowerCase();
  }
  return 'ip:' + clientIp(req);
}

function publicRateLimited(req, body) {
  if (!Number.isFinite(PUBLIC_RATE_LIMIT) || PUBLIC_RATE_LIMIT <= 0) return false;
  const now = Date.now();
  const key = publicRateKey(req, body);
  let bucket = publicRateBuckets.get(key);
  if (!bucket || bucket.reset <= now) {
    bucket = { count: 0, reset: now + PUBLIC_RATE_WINDOW_MS };
    publicRateBuckets.set(key, bucket);
  }
  bucket.count += 1;
  if (publicRateBuckets.size > 5000) {
    for (const [k, value] of publicRateBuckets) {
      if (value.reset <= now) publicRateBuckets.delete(k);
    }
    while (publicRateBuckets.size > 5000) {
      publicRateBuckets.delete(publicRateBuckets.keys().next().value);
    }
  }
  return bucket.count > PUBLIC_RATE_LIMIT;
}

function adminKeyRecord(record, devices) {
  const related = devices.filter((d) => d.accountKey === record.hash);
  const active = related.filter((d) => d.status !== 'revoked').length;
  return {
    id: record.hash,
    hash: record.hash,
    prefix: record.prefix,
    label: record.label || '',
    status: record.status === 'revoked' ? 'revoked' : 'active',
    createdAt: record.createdAt || null,
    revokedAt: record.revokedAt || null,
    legacy: record.legacy === true,
    deviceCount: active,
    totalDeviceCount: related.length,
    revokedDeviceCount: related.length - active,
  };
}

function adminKeysList() {
  ensureKeysForDevices();
  const devices = Object.values(state.devices);
  return Object.values(state.keys)
    .map((record) => adminKeyRecord(record, devices))
    .sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')));
}

function adminOverview() {
  ensureKeysForDevices();
  expireFriendRequests();
  expireTrustRequests();
  const devices = Object.values(state.devices);
  const activeDevices = devices.filter((d) => d.status !== 'revoked').length;
  const keys = Object.values(state.keys);
  const shares = Object.values(state.shareCodes);
  return {
    activeDevices,
    revokedDevices: devices.length - activeDevices,
    totalDevices: devices.length,
    accounts: new Set(devices.map((d) => d.accountKey)).size,
    activeKeys: keys.filter((k) => k.status !== 'revoked').length,
    revokedKeys: keys.filter((k) => k.status === 'revoked').length,
    totalKeys: keys.length,
    friendships: state.friendships.length,
    pendingFriendRequests: state.friendRequests.filter((r) => r.status === 'pending').length,
    pendingTrustRequests: state.trustRequests.filter((r) => r.status === 'pending').length,
    activeShareCodes: shares.filter((s) => shareCodeIsActive(s)).length,
    revokedShareCodes: shares.filter((s) => !!s.revokedAt).length,
    totalShareCodes: shares.length,
    blocks: state.blocks.length,
    auditEntries: state.audit.length,
    strictKeys: !ALLOW_UNREGISTERED_KEYS,
    allowUnregisteredKeys: ALLOW_UNREGISTERED_KEYS,
    trustProxy: TRUST_PROXY,
    trustedProxyCount: TRUST_PROXY ? trustedProxyMatcher.count : 0,
  };
}

function adminDevicesList() {
  ensureKeysForDevices();
  const chosen = new Map(); // publicKeyHash -> device record
  for (const device of Object.values(state.devices)) {
    const id = publicKeyHashOf(device.publicKey);
    const current = chosen.get(id);
    if (!current) {
      chosen.set(id, device);
      continue;
    }
    if (current.status === 'revoked' && device.status !== 'revoked') {
      chosen.set(id, device);
    } else if (
      current.status === device.status &&
      String(device.activatedAt || '') >= String(current.activatedAt || '')
    ) {
      chosen.set(id, device);
    }
  }
  return [...chosen.entries()]
    .map(([id, device]) => {
      const key = state.keys[device.accountKey];
      const friendships = state.friendships.filter(
        (f) => f.accountA === device.accountKey || f.accountB === device.accountKey,
      ).length;
      const trustRequests = state.trustRequests.filter(
        (r) => r.fromDeviceKey === device.publicKey || r.toDeviceKey === device.publicKey,
      ).length;
      return {
        id,
        publicKeyHash: id,
        publicKeyPrefix: String(device.publicKey || '').slice(0, 12),
        name: device.name,
        username: device.username,
        accountId: accountId(device.accountKey),
        keyId: device.accountKey,
        keyPrefix: key ? key.prefix : null,
        keyStatus: key ? key.status : 'unknown',
        keyRevoked: !key || key.status === 'revoked',
        status: device.status === 'revoked' ? 'revoked' : 'active',
        activatedAt: device.activatedAt || null,
        lastSeenAt: device.lastSeenAt || null,
        revokedAt: device.revokedAt || null,
        friendships,
        trustRequests,
      };
    })
    .sort((a, b) => String(b.lastSeenAt || '').localeCompare(String(a.lastSeenAt || '')));
}

function adminFriendsList() {
  expireFriendRequests();
  const friendships = state.friendships.map((f) => ({
    id: f.id,
    friendId: f.id,
    accountA: accountId(f.accountA),
    accountB: accountId(f.accountB),
    userA: usernameOf(f.accountA),
    userB: usernameOf(f.accountB),
    source: f.source,
    createdAt: f.createdAt,
  }));
  const friendRequests = state.friendRequests.map((r) => ({
    id: r.id,
    requestId: r.id,
    fromAccountId: r.fromAccountId,
    toAccountId: r.toAccountId,
    fromUsername: usernameOf(findAccountKeyById(r.fromAccountId)),
    toUsername: usernameOf(findAccountKeyById(r.toAccountId)),
    fromDevicePublicKeyPrefix: String(r.fromDevicePublicKey || '').slice(0, 12),
    fromDeviceName: r.fromDeviceName || '',
    status: r.status,
    createdAt: r.createdAt,
    expiresAt: r.expiresAt,
  }));
  return {
    friendships,
    friendRequests,
    pendingFriendRequests: friendRequests.filter((r) => r.status === 'pending').length,
  };
}

function adminShareRecord(share) {
  const expired = !share.revokedAt && !shareCodeIsActive(share);
  return {
    id: share.id,
    shareId: share.id,
    codePrefix: share.codePrefix,
    accountId: accountId(share.accountKey),
    accountUser: usernameOf(share.accountKey),
    status: share.revokedAt ? 'revoked' : expired ? 'expired' : 'active',
    createdAt: share.createdAt,
    expiresAt: share.expiresAt,
    singleUse: !!share.singleUse,
    usedCount: share.usedCount || 0,
    revokedAt: share.revokedAt || null,
  };
}

function adminSharesList() {
  return Object.values(state.shareCodes)
    .map((share) => adminShareRecord(share))
    .sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')));
}

function adminTrustRequestsList() {
  expireTrustRequests();
  const trustRequests = state.trustRequests.map((r) => ({
    id: r.id,
    requestId: r.id,
    fromDeviceKeyPrefix: String(r.fromDeviceKey || '').slice(0, 12),
    fromDeviceName: r.fromDeviceName || '',
    toDeviceKeyPrefix: String(r.toDeviceKey || '').slice(0, 12),
    toDeviceName: (Object.values(state.devices).find((d) => d.publicKey === r.toDeviceKey) || {}).name || '',
    fromAccountId: accountId(r.fromAccountKey),
    toAccountId: accountId(r.toAccountKey),
    fromUsername: usernameOf(r.fromAccountKey),
    toUsername: usernameOf(r.toAccountKey),
    note: r.note || '',
    status: r.status,
    decision: r.decision || null,
    createdAt: r.createdAt || null,
    expiresAt: r.expiresAt || null,
    respondedAt: r.respondedAt || null,
    cancelReason: r.cancelReason || null,
  }));
  return {
    trustRequests,
    pendingTrustRequests: trustRequests.filter((r) => r.status === 'pending').length,
  };
}

function adminAuditList(limitRaw) {
  let limit = Number.parseInt(String(limitRaw === null || limitRaw === undefined ? '100' : limitRaw), 10);
  if (!Number.isFinite(limit) || limit <= 0) limit = 100;
  limit = Math.min(limit, AUDIT_LIMIT);
  return {
    audit: state.audit.slice(-limit).reverse(),
    total: state.audit.length,
    limit,
  };
}

function createAdminKey(req, res, body) {
  const labelRaw = body && body.label !== undefined ? String(body.label) : '';
  const label = labelRaw.trim();
  if (label.length > 80 || /[\r\n\x00]/.test(label)) {
    return fail(res, '标签无效（最多 80 个字符，且不含换行）');
  }
  ensureKeysForDevices();
  const key = 'GX1-' + crypto.randomBytes(32).toString('hex');
  const hash = keyHashOf(key);
  const prefix = keyPrefixOf(key);
  const record = {
    hash,
    prefix,
    label,
    status: 'active',
    createdAt: nowIso(),
    revokedAt: null,
  };
  state.keys[hash] = record;
  appendAudit('key.create', prefix + ' (#' + hash.slice(0, 12) + ')', 'success', label ? 'label=' + label : '', req);
  saveState();
  return send(res, 200, {
    success: true,
    key,
    record: adminKeyRecord(record, Object.values(state.devices)),
  });
}

function revokeAdminKey(req, res, body) {
  ensureKeysForDevices();
  const hash = String((body && (body.hash || body.id || body.keyHash)) || '').trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(hash)) return fail(res, 'Key 标识无效');
  const record = state.keys[hash];
  if (!record) {
    appendAudit('key.revoke', '#' + hash.slice(0, 12), 'failed', 'key not found', req);
    saveState();
    return fail(res, '未找到该激活 Key', 404);
  }
  const alreadyRevoked = record.status === 'revoked';
  const revokedAt = record.revokedAt || nowIso();
  if (!alreadyRevoked) {
    record.status = 'revoked';
    record.revokedAt = revokedAt;
  }
  let revokedDevices = 0;
  const publicKeys = new Set();
  for (const device of Object.values(state.devices)) {
    if (device.accountKey !== hash) continue;
    publicKeys.add(device.publicKey);
    if (device.status !== 'revoked') {
      device.status = 'revoked';
      device.revokedAt = revokedAt;
      revokedDevices += 1;
    }
  }
  let canceledTrustRequests = 0;
  if (publicKeys.size > 0) {
    for (const request of state.trustRequests) {
      if (
        request.status === 'pending' &&
        (publicKeys.has(request.fromDeviceKey) || publicKeys.has(request.toDeviceKey))
      ) {
        request.status = 'canceled';
        request.respondedAt = revokedAt;
        request.cancelReason = 'key_revoked';
        canceledTrustRequests += 1;
      }
    }
  }
  appendAudit(
    'key.revoke',
    record.prefix + ' (#' + hash.slice(0, 12) + ')',
    alreadyRevoked ? 'already_revoked' : 'success',
    'revokedDevices=' + revokedDevices + ' canceledTrustRequests=' + canceledTrustRequests,
    req,
  );
  saveState();
  return send(res, 200, {
    success: true,
    alreadyRevoked,
    revokedDevices,
    canceledTrustRequests,
    key: adminKeyRecord(record, Object.values(state.devices)),
  });
}

function revokeAdminDevice(req, res, body) {
  let id = '';
  if (body && typeof body.publicKey === 'string' && validPublicKey(body.publicKey.trim().toLowerCase())) {
    id = publicKeyHashOf(body.publicKey.trim().toLowerCase());
  } else {
    id = String((body && (body.id || body.publicKeyHash)) || '').trim().toLowerCase();
  }
  if (!/^[0-9a-f]{64}$/.test(id)) return fail(res, '设备标识无效');
  const publicKeys = new Set();
  for (const device of Object.values(state.devices)) {
    if (publicKeyHashOf(device.publicKey) === id) publicKeys.add(device.publicKey);
  }
  if (publicKeys.size === 0) {
    appendAudit('device.revoke', '#' + id.slice(0, 12), 'failed', 'device not found', req);
    saveState();
    return fail(res, '未找到该设备', 404);
  }
  const revokedAt = nowIso();
  let revokedDevices = 0;
  for (const device of Object.values(state.devices)) {
    if (!publicKeys.has(device.publicKey)) continue;
    if (device.status !== 'revoked') {
      device.status = 'revoked';
      device.revokedAt = revokedAt;
      revokedDevices += 1;
    }
  }
  let canceledTrustRequests = 0;
  for (const request of state.trustRequests) {
    if (
      request.status === 'pending' &&
      (publicKeys.has(request.fromDeviceKey) || publicKeys.has(request.toDeviceKey))
    ) {
      request.status = 'canceled';
      request.respondedAt = revokedAt;
      request.cancelReason = 'device_revoked';
      canceledTrustRequests += 1;
    }
  }
  const prefix = [...publicKeys][0].slice(0, 12);
  appendAudit(
    'device.revoke',
    prefix + ' (#' + id.slice(0, 12) + ')',
    'success',
    'revokedDevices=' + revokedDevices + ' canceledTrustRequests=' + canceledTrustRequests,
    req,
  );
  saveState();
  return send(res, 200, {
    success: true,
    id,
    publicKeyHash: id,
    publicKeyPrefix: prefix,
    revokedDevices,
    canceledTrustRequests,
  });
}

function revokeAdminShare(req, res, body) {
  const id = String((body && (body.shareId || body.id)) || '').trim();
  const share = state.shareCodes[id];
  if (!share) {
    appendAudit('share.revoke', '#' + id.slice(0, 12), 'failed', 'share not found', req);
    saveState();
    return fail(res, '分享码不存在', 404);
  }
  const alreadyRevoked = !!share.revokedAt;
  if (!alreadyRevoked) share.revokedAt = nowIso();
  appendAudit(
    'share.revoke',
    String(share.codePrefix || '') + ' (#' + id.slice(0, 12) + ')',
    alreadyRevoked ? 'already_revoked' : 'success',
    '',
    req,
  );
  saveState();
  return send(res, 200, {
    success: true,
    alreadyRevoked,
    share: adminShareRecord(share),
  });
}

function adminIdText(raw) {
  const value = String(raw === undefined || raw === null ? '' : raw).trim();
  if (!value || value.length > 128 || /[\r\n\x00]/.test(value)) return '';
  return value;
}

function adminAuditAndFail(req, res, action, target, result, detail, message, code) {
  appendAudit(action, target, result, detail, req);
  saveState();
  return fail(res, message, code);
}

function deleteAdminDevices(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  if (body.allRevoked === true) {
    const groups = new Map();
    for (const [token, device] of Object.entries(state.devices)) {
      const id = publicKeyHashOf(device.publicKey);
      if (!groups.has(id)) groups.set(id, []);
      groups.get(id).push([token, device]);
    }
    let deletedDevices = 0;
    let deletedRecords = 0;
    let skippedActive = 0;
    for (const entries of groups.values()) {
      const hasActive = entries.some(([, device]) => device.status !== 'revoked');
      const hasRevoked = entries.some(([, device]) => device.status === 'revoked');
      if (hasActive) {
        if (hasRevoked) skippedActive += 1;
        continue;
      }
      for (const [token] of entries) delete state.devices[token];
      deletedDevices += 1;
      deletedRecords += entries.length;
    }
    appendAudit(
      'device.delete',
      'all_revoked',
      'success',
      'deletedDevices=' + deletedDevices + ' deletedRecords=' + deletedRecords + ' skippedActive=' + skippedActive,
      req,
    );
    saveState();
    return send(res, 200, {
      success: true,
      allRevoked: true,
      deletedDevices,
      deletedRecords,
      skippedActive,
      overview: adminOverview(),
    });
  }

  let targetHash = '';
  if (body.publicKey !== undefined) {
    const publicKey = String(body.publicKey || '').trim().toLowerCase();
    if (!validPublicKey(publicKey)) {
      return adminAuditAndFail(req, res, 'device.delete', 'invalid', 'failed', 'invalid publicKey', '设备公钥无效', 400);
    }
    targetHash = publicKeyHashOf(publicKey);
  } else if (body.id !== undefined || body.publicKeyHash !== undefined) {
    targetHash = String(body.id !== undefined ? body.id : body.publicKeyHash).trim().toLowerCase();
    if (!/^[0-9a-f]{64}$/.test(targetHash)) {
      return adminAuditAndFail(req, res, 'device.delete', 'invalid', 'failed', 'invalid device hash', '设备标识无效', 400);
    }
  } else if (body.publicKeyPrefix !== undefined) {
    const prefix = String(body.publicKeyPrefix || '').trim().toLowerCase();
    if (!/^[0-9a-f]{4,64}$/.test(prefix)) {
      return adminAuditAndFail(req, res, 'device.delete', 'invalid', 'failed', 'invalid publicKeyPrefix', '设备公钥前缀无效（需 4–64 位十六进制）', 400);
    }
    const matches = new Set();
    for (const device of Object.values(state.devices)) {
      if (String(device.publicKey || '').toLowerCase().startsWith(prefix)) {
        matches.add(publicKeyHashOf(device.publicKey));
      }
    }
    if (matches.size === 0) {
      return adminAuditAndFail(req, res, 'device.delete', 'prefix:' + prefix.slice(0, 12), 'failed', 'device not found', '未找到匹配该前缀的设备', 404);
    }
    if (matches.size > 1) {
      return adminAuditAndFail(req, res, 'device.delete', 'prefix:' + prefix.slice(0, 12), 'denied', 'ambiguous prefix', '该公钥前缀匹配多个设备，请使用完整公钥哈希', 409);
    }
    targetHash = [...matches][0];
  } else {
    return adminAuditAndFail(req, res, 'device.delete', 'invalid', 'failed', 'missing device identifier', '缺少设备标识（id、publicKeyHash、publicKey 或 publicKeyPrefix）', 400);
  }

  const entries = Object.entries(state.devices).filter(([, device]) => publicKeyHashOf(device.publicKey) === targetHash);
  if (entries.length === 0) {
    return adminAuditAndFail(req, res, 'device.delete', '#' + targetHash.slice(0, 12), 'failed', 'device not found', '未找到该设备记录', 404);
  }
  if (entries.some(([, device]) => device.status !== 'revoked')) {
    return adminAuditAndFail(req, res, 'device.delete', '#' + targetHash.slice(0, 12), 'denied', 'active device exists', '该设备仍为 active，不能删除', 409);
  }
  const prefix = String(entries[0][1].publicKey || '').slice(0, 12);
  for (const [token] of entries) delete state.devices[token];
  appendAudit(
    'device.delete',
    prefix + ' (#' + targetHash.slice(0, 12) + ')',
    'success',
    'deletedRecords=' + entries.length,
    req,
  );
  saveState();
  return send(res, 200, {
    success: true,
    deleted: true,
    publicKeyHash: targetHash,
    publicKeyPrefix: prefix,
    deletedRecords: entries.length,
    overview: adminOverview(),
  });
}

function keyHasActiveDevices(hash) {
  return Object.values(state.devices).some((device) => device.accountKey === hash && device.status !== 'revoked');
}

function deleteAdminKeys(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  ensureKeysForDevices();
  if (body.allRevoked === true) {
    let deletedKeys = 0;
    let skippedActive = 0;
    for (const [hash, record] of Object.entries(state.keys)) {
      if (record.status !== 'revoked') continue;
      if (keyHasActiveDevices(hash)) {
        skippedActive += 1;
        continue;
      }
      delete state.keys[hash];
      deletedKeys += 1;
    }
    appendAudit('key.delete', 'all_revoked', 'success', 'deletedKeys=' + deletedKeys + ' skippedActive=' + skippedActive, req);
    saveState();
    return send(res, 200, {
      success: true,
      allRevoked: true,
      deletedKeys,
      skippedActive,
      overview: adminOverview(),
    });
  }

  const hash = String(body.hash !== undefined ? body.hash : (body.id !== undefined ? body.id : (body.keyHash || ''))).trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(hash)) {
    return adminAuditAndFail(req, res, 'key.delete', 'invalid', 'failed', 'invalid key hash', 'Key 标识无效', 400);
  }
  const record = state.keys[hash];
  if (!record) {
    return adminAuditAndFail(req, res, 'key.delete', '#' + hash.slice(0, 12), 'failed', 'key not found', '未找到该激活 Key', 404);
  }
  if (record.status !== 'revoked') {
    return adminAuditAndFail(req, res, 'key.delete', record.prefix + ' (#' + hash.slice(0, 12) + ')', 'denied', 'active key', '该激活 Key 仍为 active，不能删除', 409);
  }
  if (keyHasActiveDevices(hash)) {
    return adminAuditAndFail(req, res, 'key.delete', record.prefix + ' (#' + hash.slice(0, 12) + ')', 'denied', 'active devices exist', '该 Key 仍关联 active 设备，不能删除', 409);
  }
  delete state.keys[hash];
  appendAudit('key.delete', record.prefix + ' (#' + hash.slice(0, 12) + ')', 'success', 'deleted=true', req);
  saveState();
  return send(res, 200, {
    success: true,
    deleted: true,
    hash,
    prefix: record.prefix,
    overview: adminOverview(),
  });
}

function deleteAdminFriend(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  const id = adminIdText(body.friendId !== undefined ? body.friendId : body.id);
  if (!id) {
    return adminAuditAndFail(req, res, 'friend.delete', 'invalid', 'failed', 'invalid friendId', '好友 ID 无效', 400);
  }
  const index = state.friendships.findIndex((f) => f.id === id);
  if (index < 0) {
    return adminAuditAndFail(req, res, 'friend.delete', id, 'failed', 'friendship not found', '好友关系不存在', 404);
  }
  state.friendships.splice(index, 1);
  appendAudit('friend.delete', id, 'success', 'deleted=true', req);
  saveState();
  return send(res, 200, { success: true, deleted: true, friendId: id, overview: adminOverview() });
}

function deleteAdminFriendRequests(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  expireFriendRequests();
  if (body.allResolved === true || body.resolved === true) {
    let deleted = 0;
    let skippedPending = 0;
    state.friendRequests = state.friendRequests.filter((request) => {
      if (request.status === 'pending') {
        skippedPending += 1;
        return true;
      }
      deleted += 1;
      return false;
    });
    appendAudit('friend_request.delete', 'all_resolved', 'success', 'deleted=' + deleted + ' skippedPending=' + skippedPending, req);
    saveState();
    return send(res, 200, {
      success: true,
      allResolved: true,
      deleted,
      skippedPending,
      overview: adminOverview(),
    });
  }
  const id = adminIdText(body.requestId !== undefined ? body.requestId : body.id);
  if (!id) {
    return adminAuditAndFail(req, res, 'friend_request.delete', 'invalid', 'failed', 'invalid requestId', '好友申请 ID 无效', 400);
  }
  const index = state.friendRequests.findIndex((r) => r.id === id);
  if (index < 0) {
    return adminAuditAndFail(req, res, 'friend_request.delete', id, 'failed', 'friend request not found', '好友申请不存在', 404);
  }
  const request = state.friendRequests[index];
  if (request.status === 'pending') {
    return adminAuditAndFail(req, res, 'friend_request.delete', id, 'denied', 'pending friend request', '待处理好友申请不能删除，请先拒绝或取消', 409);
  }
  state.friendRequests.splice(index, 1);
  appendAudit('friend_request.delete', id, 'success', 'status=' + request.status, req);
  saveState();
  return send(res, 200, { success: true, deleted: true, requestId: id, overview: adminOverview() });
}

function deleteAdminTrustRequests(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  expireTrustRequests();
  if (body.allFinished === true || body.finished === true) {
    let deleted = 0;
    let skippedPending = 0;
    state.trustRequests = state.trustRequests.filter((request) => {
      if (request.status === 'pending') {
        skippedPending += 1;
        return true;
      }
      deleted += 1;
      return false;
    });
    appendAudit('trust_request.delete', 'all_finished', 'success', 'deleted=' + deleted + ' skippedPending=' + skippedPending, req);
    saveState();
    return send(res, 200, {
      success: true,
      allFinished: true,
      deleted,
      skippedPending,
      overview: adminOverview(),
    });
  }
  const id = adminIdText(body.requestId !== undefined ? body.requestId : body.id);
  if (!id) {
    return adminAuditAndFail(req, res, 'trust_request.delete', 'invalid', 'failed', 'invalid requestId', '信任请求 ID 无效', 400);
  }
  const index = state.trustRequests.findIndex((r) => r.id === id);
  if (index < 0) {
    return adminAuditAndFail(req, res, 'trust_request.delete', id, 'failed', 'trust request not found', '信任请求不存在', 404);
  }
  const request = state.trustRequests[index];
  if (request.status === 'pending') {
    return adminAuditAndFail(req, res, 'trust_request.delete', id, 'denied', 'pending trust request', '待处理信任请求不能删除，请先处理或取消', 409);
  }
  state.trustRequests.splice(index, 1);
  appendAudit('trust_request.delete', id, 'success', 'status=' + request.status, req);
  saveState();
  return send(res, 200, { success: true, deleted: true, requestId: id, overview: adminOverview() });
}

function shareCodeIsActive(share) {
  const expires = Date.parse(share.expiresAt);
  return !share.revokedAt && Number.isFinite(expires) && expires > Date.now();
}

function deleteAdminShares(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  if (body.allInactive === true || body.inactive === true) {
    let deleted = 0;
    let skippedActive = 0;
    for (const [id, share] of Object.entries(state.shareCodes)) {
      if (shareCodeIsActive(share)) {
        skippedActive += 1;
        continue;
      }
      delete state.shareCodes[id];
      deleted += 1;
    }
    appendAudit('share.delete', 'all_inactive', 'success', 'deleted=' + deleted + ' skippedActive=' + skippedActive, req);
    saveState();
    return send(res, 200, {
      success: true,
      allInactive: true,
      deleted,
      skippedActive,
      overview: adminOverview(),
    });
  }
  const id = adminIdText(body.shareId !== undefined ? body.shareId : body.id);
  if (!id) {
    return adminAuditAndFail(req, res, 'share.delete', 'invalid', 'failed', 'invalid shareId', '分享码 ID 无效', 400);
  }
  const share = state.shareCodes[id];
  if (!share) {
    return adminAuditAndFail(req, res, 'share.delete', '#' + id.slice(0, 12), 'failed', 'share not found', '分享码不存在', 404);
  }
  if (shareCodeIsActive(share)) {
    return adminAuditAndFail(req, res, 'share.delete', String(share.codePrefix || '') + ' (#' + id.slice(0, 12) + ')', 'denied', 'active share', '分享码仍然有效，请先撤销', 409);
  }
  delete state.shareCodes[id];
  appendAudit(
    'share.delete',
    String(share.codePrefix || '') + ' (#' + id.slice(0, 12) + ')',
    'success',
    share.revokedAt ? 'status=revoked' : 'status=expired',
    req,
  );
  saveState();
  return send(res, 200, {
    success: true,
    deleted: true,
    shareId: id,
    codePrefix: share.codePrefix || '',
    overview: adminOverview(),
  });
}

function trimAdminAudit(req, res, body) {
  body = body && typeof body === 'object' ? body : {};
  const keep = Number(body.keep);
  if (!Number.isInteger(keep) || keep < 1 || keep > AUDIT_LIMIT) {
    return adminAuditAndFail(req, res, 'audit.trim', 'audit', 'failed', 'invalid keep', 'keep 必须为 1–' + AUDIT_LIMIT + ' 的整数', 400);
  }
  const before = state.audit.length;
  const retainPrior = Math.max(0, keep - 1);
  if (retainPrior === 0) {
    state.audit = [];
  } else if (state.audit.length > retainPrior) {
    state.audit = state.audit.slice(-retainPrior);
  }
  const removed = before - state.audit.length;
  appendAudit('audit.trim', 'audit', 'success', 'keep=' + keep + ' removed=' + removed, req);
  saveState();
  return send(res, 200, {
    success: true,
    keep,
    removed,
    auditEntries: state.audit.length,
    overview: adminOverview(),
  });
}

function serveAdminPage(res) {
  if (!adminToken) return fail(res, '管理后台未启用：未配置管理令牌', 503);
  let html;
  try {
    html = fs.readFileSync(ADMIN_PAGE_FILE, 'utf8');
  } catch (_) {
    return fail(res, '管理页面文件缺失', 500);
  }
  const data = Buffer.from(html, 'utf8');
  res.writeHead(200, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': data.length,
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(data);
}

async function handleAdmin(req, res, url) {
  const pathname = url.pathname;
  let body = {};
  if (req.method === 'POST') {
    try {
      body = await readJson(req);
    } catch (e) {
      return fail(res, e.message);
    }
  }
  if (pathname === '/api/admin/login') {
    if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
    if (!requireAdmin(req, res)) return;
    appendAudit('admin.login', 'admin', 'success', '管理页面登录', req);
    saveState();
    return send(res, 200, { success: true });
  }
  if (req.method !== 'GET' && req.method !== 'POST') {
    return fail(res, '不支持的请求方法', 405);
  }
  if (!requireAdmin(req, res)) return;
  switch (pathname) {
    case '/api/admin/overview':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, adminOverview());
    case '/api/admin/keys':
      if (req.method === 'GET') return send(res, 200, { keys: adminKeysList() });
      if (req.method === 'POST') return createAdminKey(req, res, body);
      return fail(res, '仅支持 GET 或 POST', 405);
    case '/api/admin/keys/revoke':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return revokeAdminKey(req, res, body);
    case '/api/admin/devices':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, { devices: adminDevicesList() });
    case '/api/admin/devices/revoke':
    case '/api/admin/devices/unbind':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return revokeAdminDevice(req, res, body);
    case '/api/admin/friends':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, adminFriendsList());
    case '/api/admin/shares':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, { shares: adminSharesList() });
    case '/api/admin/shares/revoke':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return revokeAdminShare(req, res, body);
    case '/api/admin/devices/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminDevices(req, res, body);
    case '/api/admin/keys/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminKeys(req, res, body);
    case '/api/admin/friends/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminFriend(req, res, body);
    case '/api/admin/friend-requests/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminFriendRequests(req, res, body);
    case '/api/admin/trust-requests':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, adminTrustRequestsList());
    case '/api/admin/trust-requests/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminTrustRequests(req, res, body);
    case '/api/admin/shares/delete':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return deleteAdminShares(req, res, body);
    case '/api/admin/audit/trim':
      if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
      return trimAdminAudit(req, res, body);
    case '/api/admin/audit':
      if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
      return send(res, 200, adminAuditList(url.searchParams.get('limit')));
    default:
      return fail(res, 'not found', 404);
  }
}

async function handle(req, res) {
  const url = new URL(req.url, `http://${HOST}:${PORT}`);
  if (
    url.pathname === '/admin' ||
    url.pathname === '/admin/' ||
    url.pathname === '/admin/index.html'
  ) {
    if (req.method !== 'GET') return fail(res, '仅支持 GET', 405);
    return serveAdminPage(res);
  }
  if (url.pathname.startsWith('/api/admin/')) {
    return handleAdmin(req, res, url);
  }
  if (req.method !== 'POST') return fail(res, '仅支持 POST', 405);
  let body;
  try {
    body = await readJson(req);
  } catch (e) {
    return fail(res, e.message);
  }
  if (publicRateLimited(req, body)) {
    return fail(res, '请求过于频繁，请稍后再试', 429);
  }

  // ---------------- 设备激活（兼容 account.Client） ----------------

  if (url.pathname === '/api/device/challenge') {
    const publicKey = String(body.publicKey || '').toLowerCase();
    if (!validPublicKey(publicKey)) return fail(res, '设备公钥无效');
    if (body.key !== undefined) {
      if (!validKey(body.key)) return fail(res, '激活 Key 格式无效');
      return send(res, 200, newChallenge({ publicKey, keyHash: keyHashOf(body.key) }));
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
    const keyHash = keyHashOf(key);
    const ch = takeChallenge(String(body.challengeId || ''), { publicKey, keyHash });
    if (!ch) return fail(res, '激活挑战无效或已过期');
    if (!verifySignature(publicKey, ch.challenge, String(body.signature || ''))) {
      return fail(res, '设备签名校验失败');
    }
    const policyErr = activationKeyPolicyError(keyHash);
    if (policyErr) return fail(res, policyErr.error, policyErr.code);
    // Revoked records are audit history only; a device that unbound can be
    // activated again with the same Key or a different Key.
    let existingToken = null;
    for (const [token, device] of Object.entries(state.devices)) {
      if (device.publicKey === publicKey && device.status !== 'revoked') {
        existingToken = token;
      }
    }
    if (existingToken && state.devices[existingToken].accountKey !== keyHash) {
      return fail(res, '该设备已绑定到其他激活 Key', 409);
    }
    if (!state.keys[keyHash]) ensureKeyRecordForActivation(key, nowIso());
    const token = existingToken || crypto.randomBytes(32).toString('hex');
    const username = `self-${key.slice(4, 12)}`;
    const device = {
      publicKey,
      name,
      username,
      activatedAt: nowIso(),
      accountKey: keyHash,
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
    const targetAccount = keyHashOf(targetKey);
    if (targetAccount === own) return fail(res, '不能添加自己的账号为好友');
    if (!accountExists(targetAccount)) return fail(res, '未找到该激活 Key 对应的账号', 404);
    expireFriendRequests();
    const existing = friendshipBetween(own, targetAccount);
    if (existing) return send(res, 200, { status: 'already_friends', friendId: existing.id });
    const ownId = accountId(own);
    const targetId = accountId(targetAccount);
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
        accountB: targetAccount,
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
