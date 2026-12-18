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
const STATE = path.join(os.tmpdir(), `gullix-activation-test-${process.pid}.json`);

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
  for (let i = 0; i < 50; i++) {
    try {
      const res = await fetch(BASE + '/api/device/challenge', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}',
      });
      if (res.status === 400) return;
    } catch (_) { /* retry */ }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('server did not start');
}

async function main() {
  const child = spawn(process.execPath, [path.join(__dirname, 'server.js')], {
    env: { ...process.env, GULLIX_ACTIVATION_PORT: String(PORT), GULLIX_ACTIVATION_STATE: STATE },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  child.stderr.on('data', (d) => process.stderr.write(d));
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

    console.log('ALL TESTS PASSED');
  } finally {
    child.kill();
    try { fs.unlinkSync(STATE); } catch (_) { /* ignore */ }
  }
}

main().catch((e) => {
  console.error('TEST FAILED:', e);
  process.exit(1);
});
