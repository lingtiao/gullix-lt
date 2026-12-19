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

async function adminFetch(pathname, options = {}) {
  const headers = {};
  const token = options.token === undefined ? ADMIN_TOKEN : options.token;
  if (token) headers.Authorization = 'Bearer ' + token;
  if (options.body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(BASE + pathname, {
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

async function waitForServer() {
  await waitForBase(BASE);
}

async function main() {
  const child = spawnTestServer(PORT, STATE, {
    GULLIX_ADMIN_TOKEN: ADMIN_TOKEN,
    GULLIX_PUBLIC_RATE_LIMIT: '100',
    GULLIX_ADMIN_FAIL_LIMIT: '20',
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

    await testLegacyMigration();
    await testMissingAdminToken();

    console.log('ALL TESTS PASSED');
  } finally {
    await stopChild(child);
    try { fs.unlinkSync(STATE); } catch (_) { /* ignore */ }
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
