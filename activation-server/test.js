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
