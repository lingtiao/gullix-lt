#!/usr/bin/env node
'use strict';

/**
 * 激活/好友服务的端到端测试（使用临时 state 文件和独立端口）。
 * 运行：node test.js
 */

const assert = require('assert');
const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

const PORT = 18788;
const BASE = `http://127.0.0.1:${PORT}`;
const ADMIN_TOKEN = crypto.randomBytes(32).toString('hex');
const STATE = path.join(os.tmpdir(), `gullix-activation-test-${process.pid}.json`);

function spawnTestServer(port, statePath, extraEnv = {}) {
  const child = spawn(process.execPath, [path.join(__dirname, 'server.js')], {
    env: {
      ...process.env,
      GULLIX_ACTIVATION_PORT: String(port),
      GULLIX_ACTIVATION_STATE: statePath,
      GULLIX_ADMIN_TOKEN: '',
      GULLIX_ADMIN_TOKEN_FILE: path.join(path.dirname(statePath), 'missing-admin-token'),
      GULLIX_PUBLIC_RATE_LIMIT: '10000',
      GULLIX_ADMIN_FAIL_LIMIT: '1000',
      ...extraEnv,
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  child.stderr.on('data', (d) => process.stderr.write(d));
  return child;
}

async function stopChild(child) {
  if (!child || child.exitCode !== null) return;
  await new Promise((resolve) => {
    const timer = setTimeout(resolve, 3000);
    child.once('exit', () => {
      clearTimeout(timer);
      resolve();
    });
    try {
      child.kill();
    } catch (_) {
      clearTimeout(timer);
      resolve();
    }
  });
}

async function waitForBase(base) {
  for (let i = 0; i < 80; i += 1) {
    try {
      const res = await fetch(base + '/api/device/challenge', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}',
      });
      if (res.status === 400) return;
    } catch (_) {
      /* retry */
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('server did not start: ' + base);
}

async function postToBase(base, pathname, body) {
  const res = await fetch(base + pathname, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch (_) {
    /* ignore */
  }
  return { status: res.status, text, json };
}

async function adminRequest(base, token, pathname, options = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  if (options.body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(base + pathname, {
    method: options.method || 'GET',
    headers,
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch (_) {
    /* ignore */
  }
  return { status: res.status, headers: res.headers, text, json };
}

async function adminFetch(pathname, options = {}) {
  return adminRequest(BASE, options.token === undefined ? ADMIN_TOKEN : options.token, pathname, options);
}

async function requestAt(base, pathname, options = {}) {
  const headers = { ...(options.headers || {}) };
  if (options.body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(base + pathname, {
    method: options.method || 'GET',
    headers,
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch (_) {
    /* ignore */
  }
  return { status: res.status, headers: res.headers, text, json };
}

function randomKey() {
  return 'GX1-' + crypto.randomBytes(32).toString('hex');
}

function makeDevice() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const spki = publicKey.export({ format: 'der', type: 'spki' });
  const pubHex = Buffer.from(spki).subarray(-32).toString('hex');
  return { publicKey, privateKey, pubHex };
}

async function post(pathname, body) {
  const res = await fetch(BASE + pathname, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  return { status: res.status, json: await res.json() };
}

function sign(device, challenge) {
  return crypto.sign(null, Buffer.from(challenge, 'utf8'), device.privateKey).toString('hex');
}

async function activate(key, device, name) {
  let r = await post('/api/device/challenge', { key, publicKey: device.pubHex });
  assert.strictEqual(r.status, 200, JSON.stringify(r));
  r = await post('/api/device/activate', {
    key,
    publicKey: device.pubHex,
    name,
    challengeId: r.json.challengeId,
    signature: sign(device, r.json.challenge),
  });
  assert.strictEqual(r.status, 200, JSON.stringify(r));
  return r.json.token;
}

async function proof(device, token) {
  const r = await post('/api/device/challenge', { token, publicKey: device.pubHex });
  assert.strictEqual(r.status, 200, JSON.stringify(r));
  return {
    token,
    publicKey: device.pubHex,
    challengeId: r.json.challengeId,
    signature: sign(device, r.json.challenge),
  };
}

async function call(device, token, pathname, extra = {}) {
  return post(pathname, { ...(await proof(device, token)), ...extra });
}

async function proofAt(base, device, token) {
  const r = await postToBase(base, '/api/device/challenge', { token, publicKey: device.pubHex });
  assert.strictEqual(r.status, 200, JSON.stringify(r));
  return {
    token,
    publicKey: device.pubHex,
    challengeId: r.json.challengeId,
    signature: sign(device, r.json.challenge),
  };
}

async function callAt(base, device, token, pathname, extra = {}) {
  return postToBase(base, pathname, { ...(await proofAt(base, device, token)), ...extra });
}

async function activateAt(base, key, device, name) {
  let r = await postToBase(base, '/api/device/challenge', { key, publicKey: device.pubHex });
  assert.strictEqual(r.status, 200, JSON.stringify(r));
  r = await postToBase(base, '/api/device/' + 'activate', {
    key,
    publicKey: device.pubHex,
    name,
    challengeId: r.json.challengeId,
    signature: sign(device, r.json.challenge),
  });
  return r;
}

function emptyState(extra = {}) {
  return {
    schemaVersion: 2,
    devices: {},
    keys: {},
    friendRequests: [],
    friendships: [],
    shareCodes: {},
    trustRequests: [],
    blocks: [],
    audit: [],
    ...extra,
  };
}

async function waitForServer() {
  await waitForBase(BASE);
}

async function main() {
  const child = spawnTestServer(PORT, STATE, {
    GULLIX_ADMIN_TOKEN: ADMIN_TOKEN,
    GULLIX_PUBLIC_RATE_LIMIT: '100',
    GULLIX_ADMIN_FAIL_LIMIT: '20',
    // Existing protocol tests intentionally exercise legacy unregistered-key compatibility.
    GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS: '1',
  });
  try {
    await waitForServer();

    const key1 = randomKey();
    const key2 = randomKey();
    const key3 = randomKey();
    const a1 = makeDevice();
    const a2 = makeDevice();
    const b1 = makeDevice();
    const c1 = makeDevice();

    const tokenA1 = await activate(key1, a1, 'A1');
    const tokenA2 = await activate(key1, a2, 'A2');
    const tokenB1 = await activate(key2, b1, 'B1');
    const tokenC1 = await activate(key3, c1, 'C1');

    // 同账号设备
    let r = await call(a1, tokenA1, '/api/device/account-peers');
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.deepStrictEqual(r.json, { [a2.pubHex]: 'A2' });

    // 非法签名被拒
    r = await post('/api/friend/list', {
      token: tokenA1,
      publicKey: a1.pubHex,
      challengeId: 'bad',
      signature: '00'.repeat(64),
    });
    assert.notStrictEqual(r.status, 200);

    // A 输入 B 的 Key 发起好友申请
    r = await call(a1, tokenA1, '/api/friend/request', { targetKey: key2 });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.strictEqual(r.json.status, 'pending');
    const friendReqId = r.json.requestId;

    // 同意前双方看不到设备列表
    r = await call(a1, tokenA1, '/api/friend/list');
    assert.deepStrictEqual(r.json.friends, []);

    // B 看到申请并同意
    r = await call(b1, tokenB1, '/api/friend/requests');
    assert.strictEqual(r.json.incoming.length, 1);
    assert.strictEqual(r.json.incoming[0].requestId, friendReqId);
    r = await call(b1, tokenB1, '/api/friend/respond', { requestId: friendReqId, accept: true });
    assert.strictEqual(r.json.status, 'accepted');

    r = await call(a1, tokenA1, '/api/friend/list');
    assert.strictEqual(r.json.friends.length, 1);
    const friendB = r.json.friends[0];

    // 好友设备列表包含 B1
    r = await call(a1, tokenA1, '/api/friend/devices', { friendId: friendB.friendId });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.deepStrictEqual(r.json.devices.map((d) => d.publicKey), [b1.pubHex]);

    // 分享码直接建立好友关系
    r = await call(c1, tokenC1, '/api/share/create', { expiresInSeconds: 3600, singleUse: true });
    const share = r.json;
    assert.ok(share.code.startsWith('GS1-'));
    r = await call(b1, tokenB1, '/api/share/join', { code: share.code });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    // 一次性分享码第二次使用失败
    r = await call(a1, tokenA1, '/api/share/join', { code: share.code });
    assert.notStrictEqual(r.status, 200);

    // 信任请求：A1 请求 B1（在线）
    r = await call(a1, tokenA1, '/api/trust/request', { targetPublicKey: b1.pubHex, note: 'B1 NAS' });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const trustId = r.json.requestId;
    r = await call(b1, tokenB1, '/api/trust/pending');
    assert.strictEqual(r.json.pending.length, 1);
    assert.strictEqual(r.json.pending[0].requestId, trustId);
    r = await call(b1, tokenB1, '/api/trust/respond', { requestId: trustId, decision: 'accept' });
    assert.strictEqual(r.json.status, 'accepted');
    r = await call(a1, tokenA1, '/api/trust/outgoing');
    assert.strictEqual(r.json.outgoing[0].status, 'accepted');

    // 离线场景：A2 请求 B1，B1 之后处理
    r = await call(a2, tokenA2, '/api/trust/request', { targetPublicKey: b1.pubHex });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const offlineId = r.json.requestId;
    r = await call(b1, tokenB1, '/api/trust/pending');
    assert.strictEqual(r.json.pending.length, 1);
    r = await call(b1, tokenB1, '/api/trust/respond', { requestId: offlineId, decision: 'accept_once' });
    assert.strictEqual(r.json.status, 'accepted_once');
    r = await call(a2, tokenA2, '/api/trust/outgoing');
    assert.strictEqual(r.json.outgoing[0].status, 'accepted_once');

    // 非好友设备不能发起信任请求
    r = await call(c1, tokenC1, '/api/trust/request', { targetPublicKey: a1.pubHex });
    assert.strictEqual(r.status, 403);

    // 拉黑后无法再发请求
    r = await call(a2, tokenA2, '/api/trust/request', { targetPublicKey: b1.pubHex });
    const blockReqId = r.json.requestId;
    r = await call(b1, tokenB1, '/api/trust/respond', { requestId: blockReqId, decision: 'block' });
    assert.strictEqual(r.json.status, 'blocked');
    r = await call(a2, tokenA2, '/api/trust/request', { targetPublicKey: b1.pubHex });
    assert.strictEqual(r.status, 403);

    // 解除好友
    r = await call(a1, tokenA1, '/api/friend/remove', { friendId: friendB.friendId });
    assert.strictEqual(r.status, 200);
    r = await call(a1, tokenA1, '/api/friend/list');
    assert.deepStrictEqual(r.json.friends, []);

    // ---------------- 设备解绑 / 切换激活 Key ----------------
    const keyU1 = randomKey();
    const keyU2 = randomKey();
    const ux1 = makeDevice();
    const ux2 = makeDevice();
    const ux3 = makeDevice();
    const uy1 = makeDevice();
    const tokenX1 = await activate(keyU1, ux1, 'UX1');
    const tokenX2 = await activate(keyU1, ux2, 'UX2');
    const tokenY1 = await activate(keyU2, uy1, 'UY1');

    // 未解绑直接换 Key 仍返回 409
    let reactivate = await post('/api/device/challenge', { key: keyU2, publicKey: ux1.pubHex });
    assert.strictEqual(reactivate.status, 200, JSON.stringify(reactivate));
    r = await post('/api/device/activate', {
      key: keyU2,
      publicKey: ux1.pubHex,
      name: 'UX1',
      challengeId: reactivate.json.challengeId,
      signature: sign(ux1, reactivate.json.challenge),
    });
    assert.strictEqual(r.status, 409, JSON.stringify(r));

    // 建立账号 U1 与 U2 的好友关系
    r = await call(ux2, tokenX2, '/api/friend/request', { targetKey: keyU2 });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const uxFriendReqId = r.json.requestId;
    r = await call(uy1, tokenY1, '/api/friend/respond', { requestId: uxFriendReqId, accept: true });
    assert.strictEqual(r.json.status, 'accepted', JSON.stringify(r));
    r = await call(ux2, tokenX2, '/api/friend/list');
    assert.strictEqual(r.json.friends.length, 1);
    const friendY = r.json.friends[0];

    // 解绑前：同账号 peers 和好友设备列表都包含 UX1
    r = await call(ux2, tokenX2, '/api/device/account-peers');
    assert.deepStrictEqual(r.json, { [ux1.pubHex]: 'UX1' });
    r = await call(uy1, tokenY1, '/api/friend/devices', { friendId: friendY.friendId });
    assert.ok(r.json.devices.some((d) => d.publicKey === ux1.pubHex), JSON.stringify(r.json));
    assert.ok(r.json.devices.some((d) => d.publicKey === ux2.pubHex), JSON.stringify(r.json));

    // 两个方向的待处理信任请求都涉及 UX1
    r = await call(ux1, tokenX1, '/api/trust/request', { targetPublicKey: uy1.pubHex, note: 'from UX1' });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const trustFromX1 = r.json.requestId;
    r = await call(uy1, tokenY1, '/api/trust/request', { targetPublicKey: ux1.pubHex, note: 'to UX1' });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const trustToX1 = r.json.requestId;

    // 预签发旧 token 的设备证明（用于解绑后验证旧 token 被拒绝）
    const staleValidateProof = await proof(ux1, tokenX1);
    const stalePeersProof = await proof(ux1, tokenX1);
    const staleFriendProof = await proof(ux1, tokenX1);
    const staleTrustProof = await proof(ux1, tokenX1);

    // 无效签名解绑被拒绝，且不影响现有 token
    const badChallenge = await post('/api/device/challenge', { token: tokenX1, publicKey: ux1.pubHex });
    assert.strictEqual(badChallenge.status, 200, JSON.stringify(badChallenge));
    r = await post('/api/device/unbind', {
      token: tokenX1,
      publicKey: ux1.pubHex,
      challengeId: badChallenge.json.challengeId,
      signature: sign(uy1, badChallenge.json.challenge),
    });
    assert.strictEqual(r.status, 400, JSON.stringify(r));
    r = await call(ux1, tokenX1, '/api/device/account-peers');
    assert.strictEqual(r.status, 200, JSON.stringify(r));

    // 正确解绑
    r = await call(ux1, tokenX1, '/api/device/unbind');
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.deepStrictEqual(r.json, { success: true, status: 'unbound' });

    // 旧 token 认证全部返回 401
    r = await post('/api/device/challenge', { token: tokenX1, publicKey: ux1.pubHex });
    assert.strictEqual(r.status, 401, JSON.stringify(r));
    for (const [pathname, proofBody] of [
      ['/api/device/validate', staleValidateProof],
      ['/api/device/account-peers', stalePeersProof],
      ['/api/friend/list', staleFriendProof],
      ['/api/trust/pending', staleTrustProof],
    ]) {
      r = await post(pathname, { ...proofBody, name: 'UX1' });
      assert.strictEqual(r.status, 401, pathname + ': ' + JSON.stringify(r));
    }

    // 解绑后 account-peers / friend/devices 不再包含该设备
    r = await call(ux2, tokenX2, '/api/device/account-peers');
    assert.deepStrictEqual(r.json, {});
    r = await call(uy1, tokenY1, '/api/friend/devices', { friendId: friendY.friendId });
    assert.deepStrictEqual(r.json.devices.map((d) => d.publicKey), [ux2.pubHex]);

    // 待处理信任请求被取消为 canceled：不能再响应，发出方查询状态为 canceled
    r = await call(uy1, tokenY1, '/api/trust/respond', { requestId: trustFromX1, decision: 'accept' });
    assert.strictEqual(r.status, 400, JSON.stringify(r));
    assert.ok(String(r.json.error || '').includes('canceled'), JSON.stringify(r));
    r = await call(uy1, tokenY1, '/api/trust/outgoing');
    const canceledOutgoing = r.json.outgoing.find((o) => o.requestId === trustToX1);
    assert.ok(canceledOutgoing && canceledOutgoing.status === 'canceled', JSON.stringify(r.json));

    // 账号级好友关系保留（U1 仍有其他设备 UX2）
    r = await call(ux2, tokenX2, '/api/friend/list');
    assert.strictEqual(r.json.friends.length, 1);
    r = await call(uy1, tokenY1, '/api/friend/list');
    assert.strictEqual(r.json.friends.length, 1);

    // 解绑后可用新 Key 重新激活同一设备公钥
    const tokenX1NewKey = await activate(keyU2, ux1, 'UX1-Key2');
    assert.notStrictEqual(tokenX1NewKey, tokenX1);
    r = await call(ux1, tokenX1NewKey, '/api/device/account-peers');
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.deepStrictEqual(r.json, { [uy1.pubHex]: 'UY1' });
    r = await post('/api/device/challenge', { token: tokenX1, publicKey: ux1.pubHex });
    assert.strictEqual(r.status, 401, JSON.stringify(r));

    // 解绑后也可用同一 Key 重新激活同一设备公钥
    const tokenX3 = await activate(keyU1, ux3, 'UX3');
    r = await call(ux3, tokenX3, '/api/device/unbind');
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const tokenX3Again = await activate(keyU1, ux3, 'UX3-Again');
    assert.ok(tokenX3Again && tokenX3Again !== tokenX3);
    r = await call(ux3, tokenX3Again, '/api/device/account-peers');
    assert.strictEqual(r.status, 200, JSON.stringify(r));

    // ---------------- 管理后台 API / 页面 / 安全加固 ----------------
    let ar = await adminFetch('/admin/', { token: null });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(String(ar.headers.get('content-type') || '').includes('text/html'));
    assert.ok(ar.text.includes('Gullix 激活服务管理后台'));
    assert.ok(!ar.text.includes(ADMIN_TOKEN), 'admin page must not embed admin token');

    ar = await adminFetch('/api/admin/overview', { token: null });
    assert.strictEqual(ar.status, 401, ar.text);
    ar = await adminFetch('/api/admin/overview', { token: 'wrong-admin-token' });
    assert.strictEqual(ar.status, 401, ar.text);
    ar = await adminFetch('/api/admin/keys', { method: 'POST', token: 'wrong-admin-token', body: {} });
    assert.strictEqual(ar.status, 401, ar.text);
    ar = await adminFetch('/api/admin/login', { method: 'POST', token: ADMIN_TOKEN });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.success, true);

    ar = await adminFetch('/api/admin/overview');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.activeDevices >= 1, JSON.stringify(ar.json));
    assert.ok(ar.json.totalKeys >= 4, JSON.stringify(ar.json));
    assert.ok(typeof ar.json.accounts === 'number');
    assert.strictEqual(ar.json.audit, undefined, 'overview must only return aggregate counts');

    ar = await adminFetch('/api/admin/keys', { method: 'POST', body: { label: 'Admin E2E Key' } });
    assert.strictEqual(ar.status, 200, ar.text);
    const adminKey = ar.json.key;
    const adminKeyHash = ar.json.record.hash;
    assert.ok(/^GX1-[0-9a-f]{64}$/.test(adminKey));
    assert.strictEqual(ar.json.record.status, 'active');
    assert.strictEqual(ar.json.record.label, 'Admin E2E Key');
    assert.strictEqual(adminKeyHash, crypto.createHash('sha256').update(adminKey).digest('hex'));

    ar = await adminFetch('/api/admin/keys');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(!ar.text.includes(adminKey), 'key list must not leak plaintext admin key');
    assert.ok(!ar.text.includes(key1) && !ar.text.includes(key2) && !ar.text.includes(key3), 'key list must not leak legacy plaintext keys');
    const adminKeyListed = ar.json.keys.find((k) => k.hash === adminKeyHash);
    assert.ok(adminKeyListed && adminKeyListed.status === 'active');
    assert.strictEqual(adminKeyListed.prefix, adminKey.slice(0, 12));
    assert.ok(ar.json.keys.every((k) => k.hash && k.prefix && !('key' in k)));

    const adminDev1 = makeDevice();
    const adminDev2 = makeDevice();
    const adminDev3 = makeDevice();
    const adminToken1 = await activate(adminKey, adminDev1, 'AdminDev1');
    const adminToken2 = await activate(adminKey, adminDev2, 'AdminDev2');
    r = await call(adminDev1, adminToken1, '/api/device/account-peers');
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.deepStrictEqual(r.json, { [adminDev2.pubHex]: 'AdminDev2' });

    ar = await adminFetch('/api/admin/devices');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(!ar.text.includes(adminToken1) && !ar.text.includes(adminToken2) && !ar.text.includes(adminKey));
    assert.ok(!ar.text.includes(key1) && !ar.text.includes(adminDev1.pubHex));
    const adminDevEntry = ar.json.devices.find((d) => d.name === 'AdminDev1');
    assert.ok(adminDevEntry, JSON.stringify(ar.json.devices));
    assert.strictEqual(adminDevEntry.status, 'active');
    assert.strictEqual(adminDevEntry.keyStatus, 'active');
    assert.strictEqual(adminDevEntry.publicKeyHash, crypto.createHash('sha256').update(adminDev1.pubHex).digest('hex'));
    assert.strictEqual(adminDevEntry.publicKeyPrefix, adminDev1.pubHex.slice(0, 12));
    assert.strictEqual(adminDevEntry.keyPrefix, adminKey.slice(0, 12));

    r = await call(adminDev1, adminToken1, '/api/friend/request', { targetKey: key2 });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const adminFriendReq = r.json.requestId;
    r = await call(b1, tokenB1, '/api/friend/respond', { requestId: adminFriendReq, accept: true });
    assert.strictEqual(r.json.status, 'accepted', JSON.stringify(r));
    r = await call(b1, tokenB1, '/api/trust/request', { targetPublicKey: adminDev1.pubHex, note: 'before key revoke' });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const trustBeforeKeyRevoke = r.json.requestId;

    const staleAdminProof = await proof(adminDev1, adminToken1);
    ar = await adminFetch('/api/admin/keys/revoke', { method: 'POST', body: { hash: adminKeyHash } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.key.status, 'revoked');
    assert.ok(ar.json.key.revokedAt);
    assert.ok(ar.json.revokedDevices >= 2, JSON.stringify(ar.json));
    assert.ok(ar.json.canceledTrustRequests >= 1, JSON.stringify(ar.json));

    r = await post('/api/device/account-peers', staleAdminProof);
    assert.strictEqual(r.status, 401, JSON.stringify(r));
    r = await post('/api/device/challenge', { token: adminToken1, publicKey: adminDev1.pubHex });
    assert.strictEqual(r.status, 401, JSON.stringify(r));
    r = await call(b1, tokenB1, '/api/trust/outgoing');
    const trustCanceledByKey = r.json.outgoing.find((o) => o.requestId === trustBeforeKeyRevoke);
    assert.ok(trustCanceledByKey && trustCanceledByKey.status === 'canceled', JSON.stringify(r.json));

    r = await post('/api/device/challenge', { key: adminKey, publicKey: adminDev3.pubHex });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    r = await post('/api/device/activate', {
      key: adminKey,
      publicKey: adminDev3.pubHex,
      name: 'AdminDev3',
      challengeId: r.json.challengeId,
      signature: sign(adminDev3, r.json.challenge),
    });
    assert.strictEqual(r.status, 403, JSON.stringify(r));

    // 管理吊销设备（使用解绑测试中仍活跃的 UX2）
    r = await call(uy1, tokenY1, '/api/trust/request', { targetPublicKey: ux2.pubHex, note: 'before device revoke' });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const trustBeforeDeviceRevoke = r.json.requestId;
    const ux2DeviceId = crypto.createHash('sha256').update(ux2.pubHex).digest('hex');
    ar = await adminFetch('/api/admin/devices/revoke', { method: 'POST', body: { id: ux2DeviceId } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.revokedDevices >= 1, JSON.stringify(ar.json));
    assert.ok(ar.json.canceledTrustRequests >= 1, JSON.stringify(ar.json));

    r = await post('/api/device/challenge', { token: tokenX2, publicKey: ux2.pubHex });
    assert.strictEqual(r.status, 401, JSON.stringify(r));
    r = await call(uy1, tokenY1, '/api/friend/devices', { friendId: friendY.friendId });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    assert.ok(!r.json.devices.some((d) => d.publicKey === ux2.pubHex), JSON.stringify(r.json));
    r = await call(uy1, tokenY1, '/api/trust/outgoing');
    const trustCanceledByDevice = r.json.outgoing.find((o) => o.requestId === trustBeforeDeviceRevoke);
    assert.ok(trustCanceledByDevice && trustCanceledByDevice.status === 'canceled', JSON.stringify(r.json));

    ar = await adminFetch('/api/admin/friends');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.friendships.some((f) => f.id === friendY.friendId), JSON.stringify(ar.json.friendships));
    assert.ok(Array.isArray(ar.json.friendRequests));
    assert.ok(!ar.text.includes(tokenX2) && !ar.text.includes(key1) && !ar.text.includes(keyU1));
    assert.ok(!ar.text.includes(adminToken1) && !ar.text.includes(adminKey));

    // 管理吊销分享码
    r = await call(c1, tokenC1, '/api/share/create', { expiresInSeconds: 3600, singleUse: false });
    assert.strictEqual(r.status, 200, JSON.stringify(r));
    const adminShareId = r.json.shareId;
    const adminShareCode = r.json.code;
    ar = await adminFetch('/api/admin/shares');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.shares.some((s) => s.shareId === adminShareId && s.status === 'active'), JSON.stringify(ar.json.shares));
    assert.ok(!ar.text.includes(adminShareCode), 'shares API must not return full share code');
    ar = await adminFetch('/api/admin/shares/revoke', { method: 'POST', body: { shareId: adminShareId } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.share.status, 'revoked');
    r = await call(b1, tokenB1, '/api/share/join', { code: adminShareCode });
    assert.notStrictEqual(r.status, 200);
    assert.ok(String((r.json && r.json.error) || '').includes('撤销'), JSON.stringify(r));

    ar = await adminFetch('/api/admin/audit?limit=5');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.audit.length > 0 && ar.json.audit.length <= 5, JSON.stringify(ar.json));
    ar = await adminFetch('/api/admin/audit?limit=500');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.audit.length <= 500);
    const auditActions = new Set(ar.json.audit.map((e) => e.action));
    for (const action of ['admin.login', 'admin.auth_failed', 'key.create', 'key.revoke', 'device.revoke', 'share.revoke']) {
      assert.ok(auditActions.has(action), 'missing audit action ' + action + ': ' + [...auditActions].join(','));
    }
    assert.ok(!ar.text.includes(ADMIN_TOKEN), 'audit must not leak admin token');
    assert.ok(!ar.text.includes(adminKey), 'audit must not leak plaintext activation key');
    assert.ok(!ar.text.includes(adminToken1), 'audit must not leak device token');
    assert.ok(!ar.text.includes(adminShareCode), 'audit must not leak full share code');

    // 管理认证失败限速（会锁定当前 IP 后续管理请求，放在管理测试最后）
    let adminRateLimited = false;
    for (let i = 0; i < 24; i += 1) {
      ar = await adminFetch('/api/admin/overview', { token: 'bad-token-' + i });
      if (ar.status === 429) {
        adminRateLimited = true;
        break;
      }
      assert.strictEqual(ar.status, 401, ar.text);
    }
    assert.ok(adminRateLimited, 'admin auth failures should be rate limited');

    // 公开接口基础限流（使用独立 publicKey，不影响其他设备）
    const rateKey = randomKey();
    const rateDevice = makeDevice();
    let publicRateLimited = false;
    for (let i = 0; i < 105; i += 1) {
      r = await post('/api/device/challenge', { key: rateKey, publicKey: rateDevice.pubHex });
      if (r.status === 429) {
        publicRateLimited = true;
        break;
      }
      assert.strictEqual(r.status, 200, JSON.stringify(r));
    }
    assert.ok(publicRateLimited, 'public endpoints should be rate limited');

    await testStrictActivationKeys();
    await testAdminCleanupAPIs();
    await testTrustProxyRateLimits();
    await testLegacyMigration();
    await testMissingAdminToken();

    console.log('ALL TESTS PASSED');
  } finally {
    await stopChild(child);
    try { fs.unlinkSync(STATE); } catch (_) { /* ignore */ }
  }
}

async function testStrictActivationKeys() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gullix-strict-key-'));
  const statePath = path.join(dir, 'state.json');
  const port = 18791;
  const base = 'http://127.0.0.1:' + port;
  const adminToken = crypto.randomBytes(32).toString('hex');
  const hash = (value) => crypto.createHash('sha256').update(value).digest('hex');
  const now = new Date().toISOString();
  const oldKey = randomKey();
  const revokedKey = randomKey();
  const unregisteredKey = randomKey();
  fs.writeFileSync(statePath, JSON.stringify(emptyState({
    keys: {
      [hash(oldKey)]: { hash: hash(oldKey), prefix: oldKey.slice(0, 12), label: 'pre-existing', status: 'active', createdAt: now, revokedAt: null },
      [hash(revokedKey)]: { hash: hash(revokedKey), prefix: revokedKey.slice(0, 12), label: 'revoked', status: 'revoked', createdAt: now, revokedAt: now },
    },
  }), null, 2), { mode: 0o600 });
  let child = null;
  try {
    child = spawnTestServer(port, statePath, {
      GULLIX_ADMIN_TOKEN: adminToken,
      GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS: '0',
    });
    await waitForBase(base);
    let ar = await adminRequest(base, adminToken, '/api/admin/overview');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.strictKeys, true, JSON.stringify(ar.json));
    assert.strictEqual(ar.json.allowUnregisteredKeys, false);
    assert.strictEqual(ar.json.trustProxy, false);

    // Existing active key from state.keys remains usable in strict mode.
    const dOld = makeDevice();
    let act = await activateAt(base, oldKey, dOld, 'StrictOld');
    assert.strictEqual(act.status, 200, act.text);
    let tokenOld = act.json.token;

    // Admin-created key is immediately usable.
    ar = await adminRequest(base, adminToken, '/api/admin/keys', { method: 'POST', body: { label: 'Strict Admin' } });
    assert.strictEqual(ar.status, 200, ar.text);
    const adminKey = ar.json.key;
    const adminHash = ar.json.record.hash;
    const dAdmin = makeDevice();
    act = await activateAt(base, adminKey, dAdmin, 'StrictAdminDev');
    assert.strictEqual(act.status, 200, act.text);

    // Unregistered key must be rejected and must not be auto-registered.
    const dUn = makeDevice();
    let ch = await postToBase(base, '/api/device/challenge', { key: unregisteredKey, publicKey: dUn.pubHex });
    assert.strictEqual(ch.status, 200, JSON.stringify(ch));
    act = await postToBase(base, '/api/device/' + 'activate', {
      key: unregisteredKey,
      publicKey: dUn.pubHex,
      name: 'Unregistered',
      challengeId: ch.json.challengeId,
      signature: sign(dUn, ch.json.challenge),
    });
    assert.strictEqual(act.status, 403, act.text);
    assert.ok(String(act.json.error || '').includes('未在管理员后台登记'), act.text);
    let persisted = JSON.parse(fs.readFileSync(statePath, 'utf8'));
    assert.ok(!persisted.keys[hash(unregisteredKey)], 'unregistered key must not be auto-registered');
    assert.ok(!Object.values(persisted.devices).some((d) => d.publicKey === dUn.pubHex));

    // Revoked key must be rejected.
    const dRev = makeDevice();
    ch = await postToBase(base, '/api/device/challenge', { key: revokedKey, publicKey: dRev.pubHex });
    assert.strictEqual(ch.status, 200, JSON.stringify(ch));
    act = await postToBase(base, '/api/device/' + 'activate', {
      key: revokedKey,
      publicKey: dRev.pubHex,
      name: 'Revoked',
      challengeId: ch.json.challengeId,
      signature: sign(dRev, ch.json.challenge),
    });
    assert.strictEqual(act.status, 403, act.text);
    assert.ok(String(act.json.error || '').includes('已被吊销'), act.text);

    // Unbind then reactivate: still requires a registered non-revoked key.
    let res = await callAt(base, dOld, tokenOld, '/api/device/unbind');
    assert.strictEqual(res.status, 200, res.text);
    ch = await postToBase(base, '/api/device/challenge', { key: unregisteredKey, publicKey: dOld.pubHex });
    assert.strictEqual(ch.status, 200, JSON.stringify(ch));
    act = await postToBase(base, '/api/device/' + 'activate', {
      key: unregisteredKey,
      publicKey: dOld.pubHex,
      name: 'StrictOld',
      challengeId: ch.json.challengeId,
      signature: sign(dOld, ch.json.challenge),
    });
    assert.strictEqual(act.status, 403, act.text);
    act = await activateAt(base, oldKey, dOld, 'StrictOld');
    assert.strictEqual(act.status, 200, act.text);
    persisted = JSON.parse(fs.readFileSync(statePath, 'utf8'));
    assert.ok(persisted.keys[hash(oldKey)] && persisted.keys[hash(oldKey)].status === 'active');
    assert.ok(persisted.keys[adminHash] && persisted.keys[adminHash].status === 'active');
    assert.ok(persisted.keys[hash(revokedKey)] && persisted.keys[hash(revokedKey)].status === 'revoked');
    assert.ok(!persisted.keys[hash(unregisteredKey)]);

    // Explicit compatibility mode restores legacy auto-registration.
    await stopChild(child);
    child = null;
    const compatPort = 18792;
    const compatBase = 'http://127.0.0.1:' + compatPort;
    const compatState = path.join(dir, 'compat-state.json');
    child = spawnTestServer(compatPort, compatState, {
      GULLIX_ADMIN_TOKEN: adminToken,
      GULLIX_ACTIVATION_ALLOW_UNREGISTERED_KEYS: '1',
    });
    await waitForBase(compatBase);
    ar = await adminRequest(compatBase, adminToken, '/api/admin/overview');
    assert.strictEqual(ar.json.strictKeys, false, JSON.stringify(ar.json));
    const compatKey = randomKey();
    const dCompat = makeDevice();
    act = await activateAt(compatBase, compatKey, dCompat, 'CompatDev');
    assert.strictEqual(act.status, 200, act.text);
    const compatPersisted = JSON.parse(fs.readFileSync(compatState, 'utf8'));
    assert.ok(compatPersisted.keys[hash(compatKey)] && compatPersisted.keys[hash(compatKey)].status === 'active');
  } finally {
    await stopChild(child);
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function testAdminCleanupAPIs() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gullix-cleanup-test-'));
  const statePath = path.join(dir, 'state.json');
  const port = 18793;
  const base = 'http://127.0.0.1:' + port;
  const adminToken = crypto.randomBytes(32).toString('hex');
  const expiredCode = 'GS1-' + crypto.randomBytes(16).toString('hex');
  const expiredShareId = 'expiredshare000000000001';
  fs.writeFileSync(statePath, JSON.stringify(emptyState({
    shareCodes: {
      [expiredShareId]: {
        id: expiredShareId,
        accountKey: crypto.createHash('sha256').update('GX1-placeholder').digest('hex'),
        codeHash: crypto.createHash('sha256').update(expiredCode).digest('hex'),
        codePrefix: expiredCode.slice(0, 10),
        createdAt: new Date(Date.now() - 7200 * 1000).toISOString(),
        expiresAt: new Date(Date.now() - 3600 * 1000).toISOString(),
        singleUse: false,
        usedCount: 0,
        revokedAt: null,
      },
    },
  }), null, 2), { mode: 0o600 });
  let child = null;
  try {
    child = spawnTestServer(port, statePath, { GULLIX_ADMIN_TOKEN: adminToken });
    await waitForBase(base);
    const admin = (pathname, options = {}) => adminRequest(base, adminToken, pathname, options);
    const adminOk = async (pathname, options = {}) => {
      const res = await admin(pathname, options);
      assert.ok(res.status >= 200 && res.status < 300, pathname + ' -> ' + res.status + ' ' + res.text);
      return res.json;
    };
    const createKey = async (label) => {
      const res = await admin('/api/admin/keys', { method: 'POST', body: { label } });
      assert.strictEqual(res.status, 200, res.text);
      return { key: res.json.key, hash: res.json.record.hash, prefix: res.json.record.prefix };
    };
    const activateDevice = async (key, device, name) => {
      const res = await activateAt(base, key, device, name);
      assert.strictEqual(res.status, 200, res.text);
      return res.json.token;
    };
    const adminEndpoints = [
      ['POST', '/api/admin/devices/delete'],
      ['POST', '/api/admin/keys/delete'],
      ['POST', '/api/admin/friends/delete'],
      ['POST', '/api/admin/friend-requests/delete'],
      ['GET', '/api/admin/trust-requests'],
      ['POST', '/api/admin/trust-requests/delete'],
      ['POST', '/api/admin/shares/delete'],
      ['POST', '/api/admin/audit/trim'],
    ];
    for (const [method, pathname] of adminEndpoints) {
      const res = await adminRequest(base, null, pathname, { method, body: method === 'POST' ? {} : undefined });
      assert.strictEqual(res.status, 401, pathname + ': ' + res.status + ' ' + res.text);
    }

    const kA = await createKey('cleanup-active-A');
    const kO = await createKey('cleanup-active-O');
    const kT = await createKey('cleanup-active-T');
    const kR = await createKey('cleanup-revoked-R');
    const kRE = await createKey('cleanup-revoked-empty');
    const devA = makeDevice();
    const devO = makeDevice();
    const devT = makeDevice();
    const devR1 = makeDevice();
    const devR2 = makeDevice();
    const devM = makeDevice();
    const tokenA = await activateDevice(kA.key, devA, 'CleanA');
    const tokenO = await activateDevice(kO.key, devO, 'CleanO');
    const tokenT = await activateDevice(kT.key, devT, 'CleanT');
    await activateDevice(kR.key, devR1, 'CleanR1');
    await activateDevice(kR.key, devR2, 'CleanR2');
    await activateDevice(kR.key, devM, 'CleanM');
    let ar = await admin('/api/admin/keys/revoke', { method: 'POST', body: { hash: kR.hash } });
    assert.strictEqual(ar.status, 200, ar.text);
    await activateDevice(kA.key, devM, 'CleanM');
    ar = await admin('/api/admin/keys/revoke', { method: 'POST', body: { hash: kRE.hash } });
    assert.strictEqual(ar.status, 200, ar.text);

    // Social fixtures
    let r = await callAt(base, devA, tokenA, '/api/friend/request', { targetKey: kO.key });
    assert.strictEqual(r.status, 200, r.text);
    const acceptedFriendReqId = r.json.requestId;
    r = await callAt(base, devO, tokenO, '/api/friend/respond', { requestId: acceptedFriendReqId, accept: true });
    assert.strictEqual(r.status, 200, r.text);
    r = await callAt(base, devO, tokenO, '/api/friend/request', { targetKey: kT.key });
    assert.strictEqual(r.status, 200, r.text);
    const pendingFriendReqId = r.json.requestId;
    r = await callAt(base, devA, tokenA, '/api/share/create', { expiresInSeconds: 3600 });
    assert.strictEqual(r.status, 200, r.text);
    const activeShareCode = r.json.code;
    const activeShareId = r.json.shareId;
    r = await callAt(base, devA, tokenA, '/api/share/create', { expiresInSeconds: 3600 });
    assert.strictEqual(r.status, 200, r.text);
    const revokedShareCode = r.json.code;
    const revokedShareId = r.json.shareId;
    r = await callAt(base, devA, tokenA, '/api/share/revoke', { shareId: revokedShareId });
    assert.strictEqual(r.status, 200, r.text);
    r = await callAt(base, devA, tokenA, '/api/trust/request', { targetPublicKey: devO.pubHex, note: 'accepted' });
    const trustAcceptedId = r.json.requestId;
    r = await callAt(base, devO, tokenO, '/api/trust/respond', { requestId: trustAcceptedId, decision: 'accept' });
    assert.strictEqual(r.status, 200, r.text);
    r = await callAt(base, devO, tokenO, '/api/trust/request', { targetPublicKey: devA.pubHex, note: 'accepted_once' });
    const trustOnceId = r.json.requestId;
    r = await callAt(base, devA, tokenA, '/api/trust/respond', { requestId: trustOnceId, decision: 'accept_once' });
    assert.strictEqual(r.status, 200, r.text);
    r = await callAt(base, devO, tokenO, '/api/trust/request', { targetPublicKey: devA.pubHex, note: 'pending' });
    const trustPendingId = r.json.requestId;

    // Share code deletion rules
    ar = await admin('/api/admin/shares');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(!ar.text.includes(activeShareCode) && !ar.text.includes(revokedShareCode) && !ar.text.includes(expiredCode));
    assert.ok(ar.json.shares.some((s) => s.shareId === expiredShareId && s.status === 'expired'));
    assert.ok(ar.json.shares.some((s) => s.shareId === activeShareId && s.status === 'active'));
    assert.ok(ar.json.shares.some((s) => s.shareId === revokedShareId && s.status === 'revoked'));
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { shareId: activeShareId } });
    assert.strictEqual(ar.status, 409, ar.text);
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { allInactive: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 2, ar.text);
    assert.strictEqual(ar.json.overview.activeShareCodes, 1, ar.text);
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { shareId: expiredShareId } });
    assert.strictEqual(ar.status, 404, ar.text);
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { allInactive: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 0, ar.text);
    await adminOk('/api/admin/shares/revoke', { method: 'POST', body: { shareId: activeShareId } });
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { shareId: activeShareId } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.overview.totalShareCodes, 0, ar.text);
    ar = await admin('/api/admin/shares/delete', { method: 'POST', body: { shareId: activeShareId } });
    assert.strictEqual(ar.status, 404, ar.text);

    // Friend request deletion rules
    ar = await admin('/api/admin/friends');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.ok(ar.json.friendships.length === 1 && ar.json.friendships.every((f) => f.friendId && f.friendId === f.id));
    assert.ok(ar.json.friendRequests.every((rq) => rq.requestId && rq.requestId === rq.id));
    assert.ok(!ar.text.includes(devA.pubHex) && !ar.text.includes(kA.key));
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { requestId: pendingFriendReqId } });
    assert.strictEqual(ar.status, 409, ar.text);
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { allResolved: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 1, ar.text);
    assert.ok(ar.json.skippedPending >= 1, ar.text);
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { requestId: acceptedFriendReqId } });
    assert.strictEqual(ar.status, 404, ar.text);
    r = await callAt(base, devT, tokenT, '/api/friend/respond', { requestId: pendingFriendReqId, accept: false });
    assert.strictEqual(r.status, 200, r.text);
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { requestId: pendingFriendReqId } });
    assert.strictEqual(ar.status, 200, ar.text);
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { requestId: pendingFriendReqId } });
    assert.strictEqual(ar.status, 404, ar.text);
    ar = await admin('/api/admin/friend-requests/delete', { method: 'POST', body: { allResolved: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 0, ar.text);

    // Trust request deletion rules
    ar = await admin('/api/admin/trust-requests');
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.trustRequests.length, 3, ar.text);
    assert.ok(ar.json.trustRequests.every((x) => x.requestId && x.id === x.requestId && x.fromDeviceKeyPrefix && x.toDeviceKeyPrefix));
    assert.ok(!ar.text.includes(devA.pubHex) && !ar.text.includes(devO.pubHex));
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { requestId: trustPendingId } });
    assert.strictEqual(ar.status, 409, ar.text);
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { requestId: trustAcceptedId } });
    assert.strictEqual(ar.status, 200, ar.text);
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { requestId: trustAcceptedId } });
    assert.strictEqual(ar.status, 404, ar.text);
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { allFinished: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 1, ar.text);
    assert.ok(ar.json.skippedPending >= 1, ar.text);
    r = await callAt(base, devO, tokenO, '/api/trust/cancel', { requestId: trustPendingId });
    assert.strictEqual(r.status, 200, r.text);
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { requestId: trustPendingId } });
    assert.strictEqual(ar.status, 200, ar.text);
    ar = await admin('/api/admin/trust-requests/delete', { method: 'POST', body: { allFinished: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deleted, 0, ar.text);

    // Friendship deletion
    ar = await admin('/api/admin/friends');
    assert.strictEqual(ar.json.friendships.length, 1, ar.text);
    const friendId = ar.json.friendships[0].friendId;
    ar = await admin('/api/admin/friends/delete', { method: 'POST', body: { friendId } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.overview.friendships, 0, ar.text);
    r = await callAt(base, devA, tokenA, '/api/friend/list');
    assert.strictEqual(r.status, 200, r.text);
    assert.deepStrictEqual(r.json.friends, []);
    r = await callAt(base, devO, tokenO, '/api/friend/list');
    assert.deepStrictEqual(r.json.friends, []);
    ar = await admin('/api/admin/friends/delete', { method: 'POST', body: { friendId } });
    assert.strictEqual(ar.status, 404, ar.text);

    // Device deletion rules
    ar = await admin('/api/admin/devices');
    assert.strictEqual(ar.status, 200, ar.text);
    const rowA = ar.json.devices.find((d) => d.name === 'CleanA' && d.status === 'active');
    const rowM = ar.json.devices.find((d) => d.name === 'CleanM' && d.status === 'active');
    assert.ok(rowA && rowM && rowM.id === crypto.createHash('sha256').update(devM.pubHex).digest('hex'));
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { id: rowA.id } });
    assert.strictEqual(ar.status, 409, ar.text);
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { publicKey: devM.pubHex } });
    assert.strictEqual(ar.status, 409, ar.text);
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { publicKeyPrefix: devR1.pubHex.slice(0, 12) } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.overview.revokedDevices, 2, ar.text);
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { publicKeyPrefix: devR1.pubHex.slice(0, 12) } });
    assert.strictEqual(ar.status, 404, ar.text);
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { allRevoked: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deletedDevices, 1, ar.text);
    assert.strictEqual(ar.json.skippedActive, 1, ar.text);
    assert.strictEqual(ar.json.overview.revokedDevices, 1, ar.text);
    ar = await admin('/api/admin/devices/delete', { method: 'POST', body: { allRevoked: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deletedDevices, 0, ar.text);
    assert.strictEqual(ar.json.skippedActive, 1, ar.text);

    // Key deletion rules
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { hash: kA.hash } });
    assert.strictEqual(ar.status, 409, ar.text);
    // kR still has a revoked device record (M old) but no active device: deletion is allowed and must not resurrect.
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { hash: kR.hash } });
    assert.strictEqual(ar.status, 200, ar.text);
    ar = await admin('/api/admin/keys');
    assert.ok(!ar.json.keys.some((k) => k.hash === kR.hash), 'deleted revoked key must not be resurrected');
    assert.ok(ar.json.keys.some((k) => k.hash === kA.hash && k.status === 'active'));
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { hash: kR.hash } });
    assert.strictEqual(ar.status, 404, ar.text);
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { hash: kRE.hash } });
    assert.strictEqual(ar.status, 200, ar.text);
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { allRevoked: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deletedKeys, 0, ar.text);
    const kBatch = await createKey('cleanup-batch-revoked');
    await adminOk('/api/admin/keys/revoke', { method: 'POST', body: { hash: kBatch.hash } });
    ar = await admin('/api/admin/keys/delete', { method: 'POST', body: { allRevoked: true } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.deletedKeys, 1, ar.text);
    assert.strictEqual(ar.json.overview.revokedKeys, 0, ar.text);

    // Audit coverage and trim
    ar = await admin('/api/admin/audit?limit=500');
    assert.strictEqual(ar.status, 200, ar.text);
    const actions = new Set(ar.json.audit.map((e) => e.action));
    for (const action of ['device.delete', 'key.delete', 'friend.delete', 'friend_request.delete', 'trust_request.delete', 'share.delete']) {
      assert.ok(actions.has(action), 'missing audit action ' + action + ': ' + [...actions].join(','));
    }
    assert.ok(!ar.text.includes(devA.pubHex) && !ar.text.includes(devM.pubHex), 'audit must not contain full device public keys');
    assert.ok(!ar.text.includes(kA.key) && !ar.text.includes(kBatch.key), 'audit must not contain activation keys');
    assert.ok(!ar.text.includes(activeShareCode) && !ar.text.includes(revokedShareCode) && !ar.text.includes(expiredCode));
    ar = await admin('/api/admin/audit/trim', { method: 'POST', body: { keep: 0 } });
    assert.strictEqual(ar.status, 400, ar.text);
    ar = await admin('/api/admin/audit/trim', { method: 'POST', body: { keep: 501 } });
    assert.strictEqual(ar.status, 400, ar.text);
    ar = await admin('/api/admin/audit/trim', { method: 'POST', body: { keep: 5 } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.auditEntries, 5, ar.text);
    assert.ok(ar.json.removed > 0, ar.text);
    assert.strictEqual(ar.json.overview.auditEntries, 5, ar.text);
    ar = await admin('/api/admin/audit?limit=500');
    assert.strictEqual(ar.json.audit.length, 5, ar.text);
    assert.strictEqual(ar.json.total, 5, ar.text);
    assert.strictEqual(ar.json.audit[0].action, 'audit.trim', JSON.stringify(ar.json.audit[0]));
    ar = await admin('/api/admin/audit/trim', { method: 'POST', body: { keep: 1 } });
    assert.strictEqual(ar.status, 200, ar.text);
    assert.strictEqual(ar.json.auditEntries, 1, ar.text);
    assert.strictEqual(ar.json.overview.auditEntries, 1, ar.text);
    ar = await admin('/api/admin/audit?limit=500');
    assert.strictEqual(ar.json.audit.length, 1, ar.text);
    assert.strictEqual(ar.json.audit[0].action, 'audit.trim', JSON.stringify(ar.json.audit[0]));
    ar = await admin('/api/admin/keys');
    assert.ok(!ar.json.keys.some((k) => k.hash === kR.hash), 'deleted revoked key must stay deleted after later saves');
  } finally {
    await stopChild(child);
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function testTrustProxyRateLimits() {
  const adminToken = crypto.randomBytes(32).toString('hex');
  let child = null;
  const dirs = [];
  const makeState = () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gullix-proxy-test-'));
    dirs.push(dir);
    return { dir, statePath: path.join(dir, 'state.json') };
  };
  try {
    // 1) Trust proxy disabled: spoofed headers are ignored and share the socket-IP bucket.
    {
      const { statePath } = makeState();
      const port = 18794;
      const base = 'http://127.0.0.1:' + port;
      child = spawnTestServer(port, statePath, {
        GULLIX_ADMIN_TOKEN: adminToken,
        GULLIX_PUBLIC_RATE_LIMIT: '3',
        GULLIX_ADMIN_FAIL_LIMIT: '2',
        GULLIX_TRUST_PROXY: '0',
      });
      await waitForBase(base);
      for (let i = 0; i < 2; i += 1) {
        const res = await requestAt(base, '/api/device/challenge', {
          method: 'POST',
          headers: { 'X-Real-IP': '203.0.113.' + (10 + i), 'X-Forwarded-For': '198.51.100.' + (10 + i) },
          body: {},
        });
        assert.strictEqual(res.status, 400, 'trust-disabled public request ' + i + ': ' + res.text);
      }
      let res = await requestAt(base, '/api/device/challenge', {
        method: 'POST',
        headers: { 'X-Real-IP': '203.0.113.99', 'X-Forwarded-For': '198.51.100.99' },
        body: {},
      });
      assert.strictEqual(res.status, 429, 'trust-disabled headers must not bypass shared IP bucket: ' + res.text);
      for (let i = 0; i < 2; i += 1) {
        const ar = await requestAt(base, '/api/admin/overview', {
          headers: { Authorization: 'Bearer bad-' + i, 'X-Real-IP': '203.0.113.' + (20 + i) },
        });
        assert.strictEqual(ar.status, 401, ar.text);
      }
      const limited = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-final', 'X-Real-IP': '203.0.113.99' },
      });
      assert.strictEqual(limited.status, 429, 'trust-disabled admin headers must not bypass limiter: ' + limited.text);
      await stopChild(child); child = null;
    }

    // 2) Trust proxy enabled from loopback: X-Real-IP / X-Forwarded-For last hop separate clients.
    {
      const { statePath } = makeState();
      const port = 18795;
      const base = 'http://127.0.0.1:' + port;
      child = spawnTestServer(port, statePath, {
        GULLIX_ADMIN_TOKEN: adminToken,
        GULLIX_PUBLIC_RATE_LIMIT: '3',
        GULLIX_ADMIN_FAIL_LIMIT: '2',
        GULLIX_TRUST_PROXY: '1',
      });
      await waitForBase(base);
      let ar = await adminRequest(base, adminToken, '/api/admin/overview');
      assert.strictEqual(ar.json.trustProxy, true, ar.text);
      assert.strictEqual(ar.json.trustedProxyCount, 2, ar.text);
      // X-Real-IP separates client A and B.
      for (let i = 0; i < 3; i += 1) {
        const res = await requestAt(base, '/api/device/challenge', {
          method: 'POST', headers: { 'X-Real-IP': '203.0.113.10' }, body: {},
        });
        assert.strictEqual(res.status, 400, 'clientA ' + i + ': ' + res.text);
      }
      let res = await requestAt(base, '/api/device/challenge', {
        method: 'POST', headers: { 'X-Real-IP': '203.0.113.10' }, body: {},
      });
      assert.strictEqual(res.status, 429, 'clientA should be limited: ' + res.text);
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST', headers: { 'X-Real-IP': '203.0.113.11' }, body: {},
      });
      assert.strictEqual(res.status, 400, 'clientB must not share clientA bucket: ' + res.text);
      // X-Forwarded-For: last hop is used; spoofed leading values share one bucket.
      for (let i = 0; i < 3; i += 1) {
        const xff = '198.51.100.' + (30 + i) + ', 203.0.113.20';
        const xres = await requestAt(base, '/api/device/challenge', {
          method: 'POST', headers: { 'X-Forwarded-For': xff }, body: {},
        });
        assert.strictEqual(xres.status, 400, 'xff last-hop ' + i + ': ' + xres.text);
      }
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST', headers: { 'X-Forwarded-For': '198.51.100.99, 203.0.113.20' }, body: {},
      });
      assert.strictEqual(res.status, 429, 'spoofed leading xff must not bypass last-hop bucket: ' + res.text);
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST', headers: { 'X-Forwarded-For': '198.51.100.1, 203.0.113.21' }, body: {},
      });
      assert.strictEqual(res.status, 400, 'different xff last hop must be separate: ' + res.text);
      // X-Real-IP takes precedence over X-Forwarded-For last hop.
      for (let i = 0; i < 3; i += 1) {
        const pres = await requestAt(base, '/api/device/challenge', {
          method: 'POST',
          headers: { 'X-Real-IP': '203.0.113.30', 'X-Forwarded-For': '198.51.100.1, 203.0.113.31' },
          body: {},
        });
        assert.strictEqual(pres.status, 400, 'x-real ip precedence ' + i + ': ' + pres.text);
      }
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST',
        headers: { 'X-Real-IP': '203.0.113.30', 'X-Forwarded-For': '198.51.100.1, 203.0.113.31' },
        body: {},
      });
      assert.strictEqual(res.status, 429, 'X-Real-IP should drive precedence bucket: ' + res.text);
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST',
        headers: { 'X-Real-IP': '203.0.113.31', 'X-Forwarded-For': '198.51.100.1, 203.0.113.30' },
        body: {},
      });
      assert.strictEqual(res.status, 400, 'second X-Real-IP bucket must be separate: ' + res.text);
      // token/publicKey priority remains unchanged even when the client IP bucket is exhausted.
      const dev = makeDevice();
      const key = randomKey();
      res = await requestAt(base, '/api/device/challenge', {
        method: 'POST',
        headers: { 'X-Real-IP': '203.0.113.10' },
        body: { key, publicKey: dev.pubHex },
      });
      assert.strictEqual(res.status, 200, 'publicKey bucket must take priority over limited IP bucket: ' + res.text);
      // Admin auth failures separate by resolved client IP.
      for (let i = 0; i < 2; i += 1) {
        const ares = await requestAt(base, '/api/admin/overview', {
          headers: { Authorization: 'Bearer bad-' + i, 'X-Real-IP': '203.0.113.40' },
        });
        assert.strictEqual(ares.status, 401, ares.text);
      }
      let ares = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-final', 'X-Real-IP': '203.0.113.40' },
      });
      assert.strictEqual(ares.status, 429, 'admin failures must be limited per X-Real-IP: ' + ares.text);
      ares = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-other', 'X-Real-IP': '203.0.113.41' },
      });
      assert.strictEqual(ares.status, 401, 'different client must not share admin failure bucket: ' + ares.text);
      // XFF last hop admin failure separation and spoof resistance.
      for (let i = 0; i < 2; i += 1) {
        const xres = await requestAt(base, '/api/admin/overview', {
          headers: { Authorization: 'Bearer bad-x-' + i, 'X-Forwarded-For': '198.51.100.' + (50 + i) + ', 203.0.113.50' },
        });
        assert.strictEqual(xres.status, 401, xres.text);
      }
      ares = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-x-final', 'X-Forwarded-For': '198.51.100.99, 203.0.113.50' },
      });
      assert.strictEqual(ares.status, 429, 'spoofed leading xff must not bypass admin last-hop bucket: ' + ares.text);
      ares = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-x-other', 'X-Forwarded-For': '198.51.100.99, 203.0.113.51' },
      });
      assert.strictEqual(ares.status, 401, 'different admin xff last hop must be separate: ' + ares.text);
      // Successful admin login from trusted proxy logs resolved IP.
      const login = await requestAt(base, '/api/admin/login', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + adminToken, 'X-Real-IP': '203.0.113.41' },
        body: {},
      });
      assert.strictEqual(login.status, 200, login.text);
      const audit = await adminRequest(base, adminToken, '/api/admin/audit?limit=1');
      assert.strictEqual(audit.status, 200, audit.text);
      assert.strictEqual(audit.json.audit[0].action, 'admin.login', JSON.stringify(audit.json.audit[0]));
      assert.strictEqual(audit.json.audit[0].ip, '203.0.113.41', JSON.stringify(audit.json.audit[0]));
      await stopChild(child); child = null;
    }

    // 3) Enabled trust proxy but peer not in trusted proxy list: headers ignored.
    {
      const { statePath } = makeState();
      const port = 18796;
      const base = 'http://127.0.0.1:' + port;
      child = spawnTestServer(port, statePath, {
        GULLIX_ADMIN_TOKEN: adminToken,
        GULLIX_PUBLIC_RATE_LIMIT: '3',
        GULLIX_ADMIN_FAIL_LIMIT: '2',
        GULLIX_TRUST_PROXY: '1',
        GULLIX_TRUSTED_PROXIES: '192.0.2.0/24',
      });
      await waitForBase(base);
      for (let i = 0; i < 2; i += 1) {
        const res = await requestAt(base, '/api/device/challenge', {
          method: 'POST', headers: { 'X-Real-IP': '203.0.113.' + (60 + i) }, body: {},
        });
        assert.strictEqual(res.status, 400, res.text);
      }
      let res = await requestAt(base, '/api/device/challenge', {
        method: 'POST', headers: { 'X-Real-IP': '203.0.113.99' }, body: {},
      });
      assert.strictEqual(res.status, 429, 'non-trusted proxy headers must be ignored: ' + res.text);
      for (let i = 0; i < 2; i += 1) {
        const ares = await requestAt(base, '/api/admin/overview', {
          headers: { Authorization: 'Bearer bad-' + i, 'X-Real-IP': '203.0.113.' + (70 + i) },
        });
        assert.strictEqual(ares.status, 401, ares.text);
      }
      const ares = await requestAt(base, '/api/admin/overview', {
        headers: { Authorization: 'Bearer bad-final', 'X-Real-IP': '203.0.113.99' },
      });
      assert.strictEqual(ares.status, 429, 'non-trusted proxy admin headers must be ignored: ' + ares.text);
      await stopChild(child); child = null;
    }
  } finally {
    await stopChild(child);
    for (const dir of dirs) fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function testLegacyMigration() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gullix-migration-test-'));
  const statePath = path.join(dir, 'state.json');
  const oldKey1 = randomKey();
  const oldKey2 = randomKey();
  const d1 = makeDevice();
  const d2 = makeDevice();
  const d3 = makeDevice();
  const token1 = crypto.randomBytes(32).toString('hex');
  const token2 = crypto.randomBytes(32).toString('hex');
  const token3 = crypto.randomBytes(32).toString('hex');
  const now = new Date().toISOString();
  const future = new Date(Date.now() + 3600 * 1000).toISOString();
  const shareCode = 'GS1-' + crypto.randomBytes(16).toString('hex');
  const shareId = 'legacyshare0001';
  const oldAccountId = (key) => crypto.createHash('sha256').update(key).digest('hex').slice(0, 24);
  const oldState = {
    devices: {
      [token1]: { publicKey: d1.pubHex, name: 'LegacyA', username: 'self-' + oldKey1.slice(4, 12), activatedAt: now, accountKey: oldKey1, lastSeenAt: now, status: 'active' },
      [token2]: { publicKey: d2.pubHex, name: 'LegacyA2', username: 'self-' + oldKey1.slice(4, 12), activatedAt: now, accountKey: oldKey1, lastSeenAt: now, status: 'active' },
      [token3]: { publicKey: d3.pubHex, name: 'LegacyB', username: 'self-' + oldKey2.slice(4, 12), activatedAt: now, accountKey: oldKey2, lastSeenAt: now, status: 'active' },
    },
    friendRequests: [{
      id: 'legacy-freq',
      fromAccountId: oldAccountId(oldKey2),
      toAccountId: oldAccountId(oldKey1),
      fromDevicePublicKey: d3.pubHex,
      fromDeviceName: 'LegacyB',
      status: 'pending',
      createdAt: now,
      expiresAt: future,
    }],
    friendships: [{ id: 'legacy-friend', accountA: oldKey1, accountB: oldKey2, createdAt: now, source: 'key_request' }],
    shareCodes: {
      [shareId]: { id: shareId, accountKey: oldKey1, codeHash: crypto.createHash('sha256').update(shareCode).digest('hex'), codePrefix: shareCode.slice(0, 10), createdAt: now, expiresAt: future, singleUse: false, usedCount: 0, revokedAt: null },
    },
    trustRequests: [{
      id: 'legacy-trust', fromDeviceKey: d1.pubHex, fromDeviceName: 'LegacyA', fromAccountKey: oldKey1,
      toDeviceKey: d3.pubHex, toAccountKey: oldKey2, note: 'legacy', status: 'pending', createdAt: now, expiresAt: future, respondedAt: null,
    }],
    blocks: [],
  };
  fs.writeFileSync(statePath, JSON.stringify(oldState, null, 2), { mode: 0o600 });
  const tokenFile = path.join(dir, 'admin-token');
  const fileToken = crypto.randomBytes(32).toString('hex');
  fs.writeFileSync(tokenFile, fileToken + '\n', { mode: 0o600 });
  const port = 18789;
  const base = 'http://127.0.0.1:' + port;
  let child = null;
  try {
    child = spawnTestServer(port, statePath, { GULLIX_ADMIN_TOKEN_FILE: tokenFile });
    await waitForBase(base);
    const backups = fs.readdirSync(dir).filter((n) => n.startsWith('state.json.bak-migrate-v2-'));
    assert.strictEqual(backups.length, 1, JSON.stringify(fs.readdirSync(dir)));
    assert.ok(fs.readFileSync(path.join(dir, backups[0]), 'utf8').includes(oldKey1), 'backup must retain pre-migration state');
    const migrated = JSON.parse(fs.readFileSync(statePath, 'utf8'));
    assert.strictEqual(migrated.schemaVersion, 2);
    const hash1 = crypto.createHash('sha256').update(oldKey1).digest('hex');
    const hash2 = crypto.createHash('sha256').update(oldKey2).digest('hex');
    const migratedText = JSON.stringify(migrated);
    assert.ok(!migratedText.includes(oldKey1), 'migrated state must not keep legacy plaintext key1');
    assert.ok(!migratedText.includes(oldKey2), 'migrated state must not keep legacy plaintext key2');
    for (const device of Object.values(migrated.devices)) {
      assert.ok(/^[0-9a-f]{64}$/.test(device.accountKey) && !device.accountKey.startsWith('GX1-'));
    }
    assert.strictEqual(migrated.friendships[0].accountA, hash1);
    assert.strictEqual(migrated.friendships[0].accountB, hash2);
    assert.strictEqual(migrated.trustRequests[0].fromAccountKey, hash1);
    assert.strictEqual(migrated.trustRequests[0].toAccountKey, hash2);
    assert.strictEqual(migrated.shareCodes[shareId].accountKey, hash1);
    assert.ok(migrated.keys[hash1] && migrated.keys[hash1].status === 'active');
    assert.ok(migrated.keys[hash2] && migrated.keys[hash2].status === 'active');

    const legacyCall = async (device, token, pathname, extra = {}) => {
      const ch = await postToBase(base, '/api/device/challenge', { token, publicKey: device.pubHex });
      assert.strictEqual(ch.status, 200, ch.text);
      return postToBase(base, pathname, {
        token,
        publicKey: device.pubHex,
        challengeId: ch.json.challengeId,
        signature: sign(device, ch.json.challenge),
        ...extra,
      });
    };
    let lr = await legacyCall(d1, token1, '/api/device/account-peers');
    assert.strictEqual(lr.status, 200, lr.text);
    assert.deepStrictEqual(lr.json, { [d2.pubHex]: 'LegacyA2' });
    lr = await legacyCall(d1, token1, '/api/friend/list');
    assert.strictEqual(lr.status, 200, lr.text);
    assert.strictEqual(lr.json.friends.length, 1);
    assert.strictEqual(lr.json.friends[0].friendId, 'legacy-friend');
    lr = await legacyCall(d1, token1, '/api/friend/requests');
    assert.strictEqual(lr.status, 200, lr.text);
    assert.strictEqual(lr.json.incoming.length, 1);
    lr = await legacyCall(d1, token1, '/api/share/list');
    assert.strictEqual(lr.status, 200, lr.text);
    assert.ok(lr.json.shares.some((s) => s.shareId === shareId));
    lr = await legacyCall(d1, token1, '/api/trust/outgoing');
    assert.strictEqual(lr.status, 200, lr.text);
    assert.ok(lr.json.outgoing.some((o) => o.requestId === 'legacy-trust' && o.status === 'pending'));

    let res = await fetch(base + '/api/admin/overview', { headers: { Authorization: 'Bearer ' + fileToken } });
    assert.strictEqual(res.status, 200);
    res = await fetch(base + '/admin/');
    assert.strictEqual(res.status, 200);
    const pageText = await res.text();
    assert.ok(!pageText.includes(fileToken), 'admin page must not embed file admin token');

    await stopChild(child);
    child = null;
    const beforeRestart = fs.readFileSync(statePath, 'utf8');
    const beforeBackups = fs.readdirSync(dir).filter((n) => n.startsWith('state.json.bak-migrate-v2-')).length;
    child = spawnTestServer(port, statePath, { GULLIX_ADMIN_TOKEN_FILE: tokenFile });
    await waitForBase(base);
    const afterRestart = fs.readFileSync(statePath, 'utf8');
    const afterBackups = fs.readdirSync(dir).filter((n) => n.startsWith('state.json.bak-migrate-v2-')).length;
    assert.strictEqual(afterBackups, beforeBackups, 'restart must not create another migration backup');
    assert.strictEqual(afterRestart, beforeRestart, 'migrated state must be stable across restart');
  } finally {
    await stopChild(child);
    try { fs.rmSync(dir, { recursive: true, force: true }); } catch (_) {}
  }
}

async function testMissingAdminToken() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gullix-missing-admin-'));
  const statePath = path.join(dir, 'state.json');
  const port = 18790;
  const base = 'http://127.0.0.1:' + port;
  let child = null;
  try {
    child = spawnTestServer(port, statePath, {
      GULLIX_ADMIN_TOKEN: '',
      GULLIX_ADMIN_TOKEN_FILE: path.join(dir, 'no-such-admin-token'),
    });
    await waitForBase(base);
    let res = await fetch(base + '/api/admin/overview');
    assert.strictEqual(res.status, 503);
    res = await fetch(base + '/api/admin/login', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    assert.strictEqual(res.status, 503);
    res = await fetch(base + '/admin/');
    assert.strictEqual(res.status, 503);
    res = await fetch(base + '/api/device/challenge', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    assert.strictEqual(res.status, 400);
  } finally {
    await stopChild(child);
    try { fs.rmSync(dir, { recursive: true, force: true }); } catch (_) {}
  }
}

main().catch((e) => {
  console.error('TEST FAILED:', e);
  process.exit(1);
});
