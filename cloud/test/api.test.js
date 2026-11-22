import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';

import { createApp } from '../src/app.js';
import { MemoryStore } from '../src/store.memory.js';

const SECRET = 'test-secret';

async function startServer() {
  const store = new MemoryStore();
  const app = createApp({
    store,
    jwtSecret: SECRET,
    webIndexPath: new URL('../web/index.html', import.meta.url),
  });
  const server = createServer(app.handle);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;

  async function call(path, { method = 'GET', token, body, raw } = {}) {
    const headers = {};
    if (token) headers.Authorization = `Bearer ${token}`;
    let payload;
    if (raw !== undefined) {
      payload = raw;
      headers['Content-Type'] = 'application/json';
    } else if (body !== undefined) {
      payload = JSON.stringify(body);
      headers['Content-Type'] = 'application/json';
    }
    const response = await fetch(`${base}${path}`, { method, headers, body: payload });
    const text = await response.text();
    let json = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch {
      json = text;
    }
    return { status: response.status, json, headers: response.headers };
  }

  return { base, call, server, store, close: () => new Promise((r) => server.close(r)) };
}

async function register(call, email, password = 'password123') {
  const res = await call('/api/auth/register', { method: 'POST', body: { email, password } });
  assert.equal(res.status, 201);
  return res.json;
}

test('注册、重复注册与登录', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const created = await register(ctx.call, 'Alice@Example.com');
  assert.ok(created.token);
  assert.equal(created.user.email, 'alice@example.com');
  assert.equal(created.user.passwordHash, undefined);

  const duplicate = await ctx.call('/api/auth/register', {
    method: 'POST',
    body: { email: 'alice@example.com', password: 'password123' },
  });
  assert.equal(duplicate.status, 409);
  assert.equal(duplicate.json.error, 'email_taken');

  const shortPassword = await ctx.call('/api/auth/register', {
    method: 'POST',
    body: { email: 'bob@example.com', password: 'short' },
  });
  assert.equal(shortPassword.status, 400);

  const badEmail = await ctx.call('/api/auth/register', {
    method: 'POST',
    body: { email: 'not-an-email', password: 'password123' },
  });
  assert.equal(badEmail.status, 400);

  const login = await ctx.call('/api/auth/login', {
    method: 'POST',
    body: { email: 'alice@example.com', password: 'password123' },
  });
  assert.equal(login.status, 200);
  assert.ok(login.json.token);

  const wrong = await ctx.call('/api/auth/login', {
    method: 'POST',
    body: { email: 'alice@example.com', password: 'wrong-password' },
  });
  assert.equal(wrong.status, 401);
  assert.equal(wrong.json.error, 'invalid_credentials');
});

test('未认证请求被拒绝，健康检查与 Web 客户端可访问', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const health = await ctx.call('/api/health');
  assert.equal(health.status, 200);
  assert.equal(health.json.ok, true);

  const page = await fetch(`${ctx.base}/`);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /LedgerInHand Cloud/);

  const unauthorized = await ctx.call('/api/ledgers');
  assert.equal(unauthorized.status, 401);

  const badToken = await ctx.call('/api/ledgers', { token: 'not-a-token' });
  assert.equal(badToken.status, 401);
});

test('账本与快照：创建、上传、读取、404 与非法快照', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const alice = await register(ctx.call, 'alice@example.com');

  const created = await ctx.call('/api/ledgers', {
    method: 'POST',
    token: alice.token,
    body: { name: '生活账本' },
  });
  assert.equal(created.status, 201);
  const ledgerId = created.json.ledger.id;
  assert.equal(created.json.ledger.role, 'owner');

  const empty = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: alice.token });
  assert.equal(empty.status, 404);
  assert.equal(empty.json.error, 'snapshot_not_found');

  const snapshot = { format: 'ledger-in-hand-sync', data: { accounts: [], transactions: [] } };
  const upload = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: alice.token,
    raw: JSON.stringify(snapshot),
  });
  assert.equal(upload.status, 200);
  assert.ok(upload.json.etag);
  assert.ok(upload.headers.get('etag'));

  const download = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: alice.token });
  assert.equal(download.status, 200);
  assert.deepEqual(download.json, snapshot);
  assert.equal(download.headers.get('x-snapshot-updated-at'), upload.json.updatedAt);

  const invalid = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: alice.token,
    raw: 'not-json',
  });
  assert.equal(invalid.status, 400);
  assert.equal(invalid.json.error, 'invalid_snapshot');

  const arrayBody = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: alice.token,
    raw: '[1,2,3]',
  });
  assert.equal(arrayBody.status, 400);

  const list = await ctx.call('/api/ledgers', { token: alice.token });
  assert.equal(list.json.ledgers.length, 1);
  assert.equal(list.json.ledgers[0].name, '生活账本');
  assert.ok(list.json.ledgers[0].snapshotUpdatedAt);

  const missing = await ctx.call(
    '/api/ledgers/00000000-0000-4000-8000-000000000000/snapshot',
    { token: alice.token },
  );
  assert.equal(missing.status, 404);
});

test('共享账本：成员可读写，只读成员不可写，非成员隔离', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const alice = await register(ctx.call, 'alice@example.com');
  const bob = await register(ctx.call, 'bob@example.com');
  const carol = await register(ctx.call, 'carol@example.com');

  const created = await ctx.call('/api/ledgers', {
    method: 'POST',
    token: alice.token,
    body: { name: '家庭账本' },
  });
  const ledgerId = created.json.ledger.id;
  const snapshot = { format: 'ledger-in-hand-sync', data: { shared: true } };
  await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: alice.token,
    raw: JSON.stringify(snapshot),
  });

  // 非成员看不到也无法读取
  const outsiderList = await ctx.call('/api/ledgers', { token: bob.token });
  assert.equal(outsiderList.json.ledgers.length, 0);
  const outsiderRead = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: bob.token });
  assert.equal(outsiderRead.status, 404);

  // 所有者共享给 Bob（可读写）
  const share = await ctx.call(`/api/ledgers/${ledgerId}/members`, {
    method: 'POST',
    token: alice.token,
    body: { email: 'bob@example.com', role: 'editor' },
  });
  assert.equal(share.status, 200);
  assert.equal(share.json.member.email, 'bob@example.com');

  const bobList = await ctx.call('/api/ledgers', { token: bob.token });
  assert.equal(bobList.json.ledgers.length, 1);
  assert.equal(bobList.json.ledgers[0].role, 'editor');
  const bobRead = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: bob.token });
  assert.deepEqual(bobRead.json, snapshot);

  const bobWrite = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: bob.token,
    raw: JSON.stringify({ ...snapshot, updatedBy: 'bob' }),
  });
  assert.equal(bobWrite.status, 200);

  // Carol 只读
  const shareViewer = await ctx.call(`/api/ledgers/${ledgerId}/members`, {
    method: 'POST',
    token: alice.token,
    body: { email: 'carol@example.com', role: 'viewer' },
  });
  assert.equal(shareViewer.status, 200);
  const carolRead = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: carol.token });
  assert.equal(carolRead.status, 200);
  const carolWrite = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, {
    method: 'PUT',
    token: carol.token,
    raw: JSON.stringify(snapshot),
  });
  assert.equal(carolWrite.status, 403);
  assert.equal(carolWrite.json.error, 'write_forbidden');

  // 只有所有者能共享或删除
  const bobShare = await ctx.call(`/api/ledgers/${ledgerId}/members`, {
    method: 'POST',
    token: bob.token,
    body: { email: 'carol@example.com', role: 'viewer' },
  });
  assert.equal(bobShare.status, 403);
  const bobDelete = await ctx.call(`/api/ledgers/${ledgerId}`, { method: 'DELETE', token: bob.token });
  assert.equal(bobDelete.status, 403);

  // 共享给未注册用户
  const unknown = await ctx.call(`/api/ledgers/${ledgerId}/members`, {
    method: 'POST',
    token: alice.token,
    body: { email: 'nobody@example.com' },
  });
  assert.equal(unknown.status, 404);
  assert.equal(unknown.json.error, 'user_not_found');

  const members = await ctx.call(`/api/ledgers/${ledgerId}/members`, { token: alice.token });
  assert.equal(members.json.members.length, 3);

  const removed = await ctx.call(`/api/ledgers/${ledgerId}/members/${share.json.member.userId}`, {
    method: 'DELETE',
    token: alice.token,
  });
  assert.equal(removed.status, 204);
  const bobAfter = await ctx.call(`/api/ledgers/${ledgerId}/snapshot`, { token: bob.token });
  assert.equal(bobAfter.status, 404);

  const deleted = await ctx.call(`/api/ledgers/${ledgerId}`, { method: 'DELETE', token: alice.token });
  assert.equal(deleted.status, 204);
  const gone = await ctx.call('/api/ledgers', { token: alice.token });
  assert.equal(gone.json.ledgers.length, 0);
});

test('增量变更：追加日志、游标读取、校验与只读权限', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const owner = await register(ctx.call, 'owner@example.com');
  const viewer = await register(ctx.call, 'viewer@example.com');
  const created = await ctx.call('/api/ledgers', {
    method: 'POST',
    token: owner.token,
    body: { name: '增量账本' },
  });
  const ledgerId = created.json.ledger.id;
  await ctx.call(`/api/ledgers/${ledgerId}/members`, {
    method: 'POST',
    token: owner.token,
    body: { email: 'viewer@example.com', role: 'viewer' },
  });

  const empty = await ctx.call(`/api/ledgers/${ledgerId}/changes?since=0`, {
    token: owner.token,
  });
  assert.equal(empty.status, 200);
  assert.deepEqual(empty.json, { seq: 0, ops: [] });

  const appended = await ctx.call(`/api/ledgers/${ledgerId}/changes`, {
    method: 'POST',
    token: owner.token,
    body: {
      deviceId: 'phone-a',
      ops: [
        {
          entity: 'transactions',
          id: 'txn-1',
          op: 'put',
          payload: { encrypted: true, body: 'ciphertext' },
          updatedAt: '2026-11-22T08:00:00.000Z',
        },
        {
          entity: 'accounts',
          id: 'account-old',
          op: 'delete',
          updatedAt: '2026-11-22T08:01:00.000Z',
        },
      ],
    },
  });
  assert.equal(appended.status, 200);
  assert.deepEqual(appended.json, { seq: 2, accepted: 2 });

  const all = await ctx.call(`/api/ledgers/${ledgerId}/changes?since=0`, {
    token: viewer.token,
  });
  assert.equal(all.status, 200);
  assert.equal(all.json.seq, 2);
  assert.equal(all.json.ops.length, 2);
  assert.equal(all.json.ops[0].seq, 1);
  assert.equal(all.json.ops[0].deviceId, 'phone-a');
  assert.deepEqual(all.json.ops[0].payload, { encrypted: true, body: 'ciphertext' });
  assert.equal(all.json.ops[1].op, 'delete');
  assert.equal(all.json.ops[1].payload, null);

  const incremental = await ctx.call(`/api/ledgers/${ledgerId}/changes?since=1`, {
    token: owner.token,
  });
  assert.equal(incremental.json.seq, 2);
  assert.equal(incremental.json.ops.length, 1);
  assert.equal(incremental.json.ops[0].id, 'account-old');

  const noops = await ctx.call(`/api/ledgers/${ledgerId}/changes`, {
    method: 'POST',
    token: owner.token,
    body: { deviceId: 'phone-a', ops: [] },
  });
  assert.equal(noops.status, 200);
  assert.deepEqual(noops.json, { seq: 2, accepted: 0 });

  const invalidEntity = await ctx.call(`/api/ledgers/${ledgerId}/changes`, {
    method: 'POST',
    token: owner.token,
    body: {
      ops: [{ entity: 'settings', id: 'x', op: 'delete', updatedAt: new Date().toISOString() }],
    },
  });
  assert.equal(invalidEntity.status, 400);
  assert.equal(invalidEntity.json.error, 'invalid_change_entity');

  const tooMany = await ctx.call(`/api/ledgers/${ledgerId}/changes`, {
    method: 'POST',
    token: owner.token,
    body: { ops: Array.from({ length: 501 }, () => ({})) },
  });
  assert.equal(tooMany.status, 400);
  assert.equal(tooMany.json.error, 'invalid_change_ops');

  const forbidden = await ctx.call(`/api/ledgers/${ledgerId}/changes`, {
    method: 'POST',
    token: viewer.token,
    body: { deviceId: 'viewer', ops: [] },
  });
  assert.equal(forbidden.status, 403);
  assert.equal(forbidden.json.error, 'write_forbidden');
});

test('跨域预检与 CORS 响应头', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const response = await fetch(`${ctx.base}/api/health`, { method: 'OPTIONS' });
  assert.equal(response.status, 204);
  assert.equal(response.headers.get('access-control-allow-origin'), '*');
  assert.match(response.headers.get('access-control-allow-headers') || '', /Authorization/);

  const health = await fetch(`${ctx.base}/api/health`);
  assert.equal(health.headers.get('access-control-allow-origin'), '*');
});

test('未知路由返回 404 JSON', async (t) => {
  const ctx = await startServer();
  t.after(() => ctx.close());

  const unknown = await ctx.call('/api/nope');
  assert.equal(unknown.status, 404);
  assert.equal(unknown.json.error, 'not_found');
});
