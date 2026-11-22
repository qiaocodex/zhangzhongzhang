import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';

import { hashPassword, signToken, verifyPassword, verifyToken } from './auth.js';

export class ApiError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

const MAX_BODY_BYTES = 4 * 1024 * 1024;
const MEMBER_ROLES = new Set(['editor', 'viewer']);
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
// 增量同步允许的实体类型（与客户端 AppData 字段一致）
const CHANGE_ENTITIES = new Set([
  'ledgers',
  'accounts',
  'categories',
  'transactions',
  'budgets',
  'rules',
  'tags',
]);
const MAX_CHANGE_OPS = 500;

const nowIso = (value) =>
  value instanceof Date ? value.toISOString() : new Date(value).toISOString();

async function readRawBody(req, limit = MAX_BODY_BYTES) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > limit) throw new ApiError(413, 'payload_too_large');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

async function readJsonBody(req) {
  const raw = await readRawBody(req);
  if (raw.length === 0) return {};
  try {
    return JSON.parse(raw.toString('utf8'));
  } catch {
    throw new ApiError(400, 'invalid_json');
  }
}

function requireText(value, field, { min = 1, max = 200 } = {}) {
  if (typeof value !== 'string') throw new ApiError(400, `invalid_${field}`);
  const text = value.trim();
  if (text.length < min || text.length > max) {
    throw new ApiError(400, `invalid_${field}`);
  }
  return text;
}

// 账本 ID 由服务端生成 UUID，这里只接受 UUID，避免路径穿越等异常输入
const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function requireId(value) {
  if (!UUID_RE.test(value ?? '')) throw new ApiError(404, 'ledger_not_found');
  return value;
}

function normalizeChangeOp(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new ApiError(400, 'invalid_change');
  }
  const entity = requireText(raw.entity, 'entity', { max: 32 });
  if (!CHANGE_ENTITIES.has(entity)) throw new ApiError(400, 'invalid_change_entity');
  const id = requireText(raw.id, 'id', { max: 160 });
  if (raw.op !== 'put' && raw.op !== 'delete') {
    throw new ApiError(400, 'invalid_change_op');
  }
  const updatedAt = new Date(raw.updatedAt ?? Date.now());
  if (Number.isNaN(updatedAt.getTime())) {
    throw new ApiError(400, 'invalid_change_time');
  }
  let payload = null;
  if (raw.op === 'put') {
    if (!raw.payload || typeof raw.payload !== 'object' || Array.isArray(raw.payload)) {
      throw new ApiError(400, 'invalid_change_payload');
    }
    payload = raw.payload;
  }
  return { entity, id, op: raw.op, payload, updatedAt: updatedAt.toISOString() };
}

export function createApp({
  store,
  clock = () => new Date(),
  jwtSecret,
  webIndexPath,
  corsOrigin = '*',
}) {
  if (!jwtSecret) throw new Error('jwtSecret is required');
  let cachedIndex = null;

  const corsHeaders = {
    'Access-Control-Allow-Origin': corsOrigin,
    'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization,Content-Type,If-Match',
    'Access-Control-Expose-Headers': 'ETag,Last-Modified,X-Snapshot-Updated-At',
  };

  function send(res, status, payload, headers = {}) {
    const body = payload === undefined ? '' : JSON.stringify(payload);
    res.writeHead(status, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': Buffer.byteLength(body),
      'Cache-Control': 'no-store',
      ...corsHeaders,
      ...headers,
    });
    res.end(body);
  }

  async function currentUser(req) {
    const header = req.headers.authorization ?? '';
    const match = /^Bearer\s+(.+)$/i.exec(header);
    if (!match) throw new ApiError(401, 'unauthorized');
    const claims = verifyToken(match[1].trim(), jwtSecret, clock().getTime());
    if (!claims) throw new ApiError(401, 'invalid_token');
    const user = await store.findUserById(claims.sub);
    if (!user) throw new ApiError(401, 'invalid_token');
    return user;
  }

  // 非成员统一返回 404，避免泄露账本是否存在
  async function requireLedger(id, user) {
    const ledger = await store.getLedger(id);
    const membership = ledger ? await store.getMembership(id, user.id) : null;
    if (!ledger || !membership) throw new ApiError(404, 'ledger_not_found');
    return { ledger, role: membership.role };
  }

  function publicUser(user) {
    return { id: user.id, email: user.email };
  }

  async function serveIndex(res) {
    if (cachedIndex === null) {
      cachedIndex = await readFile(webIndexPath, 'utf8');
    }
    res.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Length': Buffer.byteLength(cachedIndex),
      'Cache-Control': 'no-store',
    });
    res.end(cachedIndex);
  }

  async function route(req, res) {
    const method = req.method ?? 'GET';
    const url = new URL(req.url ?? '/', 'http://localhost');
    let path = url.pathname;
    if (path.length > 1) path = path.replace(/\/+$/, '');

    if (method === 'OPTIONS') {
      res.writeHead(204, corsHeaders);
      res.end();
      return;
    }

    if (method === 'GET' && (path === '/' || path === '/index.html')) {
      await serveIndex(res);
      return;
    }

    if (method === 'GET' && path === '/api/health') {
      send(res, 200, { ok: true, name: 'ledgerinhand-cloud', time: nowIso(clock()) });
      return;
    }

    if (method === 'POST' && path === '/api/auth/register') {
      const body = await readJsonBody(req);
      const email = requireText(body.email, 'email', { max: 254 }).toLowerCase();
      if (!EMAIL_RE.test(email)) throw new ApiError(400, 'invalid_email');
      const password = requireText(body.password, 'password', { min: 8, max: 200 });
      if (await store.findUserByEmail(email)) {
        throw new ApiError(409, 'email_taken');
      }
      const user = await store.createUser({
        email,
        passwordHash: hashPassword(password),
      });
      const token = signToken({ sub: user.id, email }, jwtSecret, {
        now: clock().getTime(),
      });
      send(res, 201, { token, user: publicUser(user) });
      return;
    }

    if (method === 'POST' && path === '/api/auth/login') {
      const body = await readJsonBody(req);
      const email = requireText(body.email, 'email', { max: 254 }).toLowerCase();
      const password = requireText(body.password, 'password', { max: 200 });
      const user = await store.findUserByEmail(email);
      if (!user || !verifyPassword(password, user.passwordHash)) {
        throw new ApiError(401, 'invalid_credentials');
      }
      const token = signToken({ sub: user.id, email }, jwtSecret, {
        now: clock().getTime(),
      });
      send(res, 200, { token, user: publicUser(user) });
      return;
    }

    const meMatch = /^\/api\/me$/.exec(path);
    if (method === 'GET' && meMatch) {
      const user = await currentUser(req);
      send(res, 200, { user: publicUser(user) });
      return;
    }

    if (path === '/api/ledgers') {
      const user = await currentUser(req);
      if (method === 'GET') {
        send(res, 200, { ledgers: await store.listLedgersForUser(user.id) });
        return;
      }
      if (method === 'POST') {
        const body = await readJsonBody(req);
        const name = requireText(body.name, 'name', { min: 1, max: 60 });
        const ledger = await store.createLedger({ name, ownerId: user.id });
        send(res, 201, { ledger });
        return;
      }
    }

    const participantsMatch = /^\/api\/ledgers\/([^/]+)\/members$/.exec(path);
    if (participantsMatch) {
      const id = requireId(participantsMatch[1]);
      const user = await currentUser(req);
      const { role } = await requireLedger(id, user);
      if (method === 'GET') {
        send(res, 200, { members: await store.listMembers(id) });
        return;
      }
      if (method === 'POST') {
        if (role !== 'owner') throw new ApiError(403, 'owner_required');
        const body = await readJsonBody(req);
        const email = requireText(body.email, 'email', { max: 254 }).toLowerCase();
        const memberRole = body.role ?? 'editor';
        if (!MEMBER_ROLES.has(memberRole)) {
          throw new ApiError(400, 'invalid_role');
        }
        const target = await store.findUserByEmail(email);
        if (!target) throw new ApiError(404, 'user_not_found');
        if (target.id === user.id) throw new ApiError(400, 'already_member');
        await store.addMember({ ledgerId: id, userId: target.id, role: memberRole });
        send(res, 200, {
          member: { userId: target.id, email: target.email, role: memberRole },
        });
        return;
      }
    }

    const memberMatch = /^\/api\/ledgers\/([^/]+)\/members\/([^/]+)$/.exec(path);
    if (method === 'DELETE' && memberMatch) {
      const id = requireId(memberMatch[1]);
      const user = await currentUser(req);
      const { role } = await requireLedger(id, user);
      if (role !== 'owner') throw new ApiError(403, 'owner_required');
      const targetId = requireId(memberMatch[2]);
      if (targetId === user.id) throw new ApiError(400, 'owner_cannot_leave');
      await store.removeMember(id, targetId);
      send(res, 204, undefined);
      return;
    }

    const snapshotMatch = /^\/api\/ledgers\/([^/]+)\/snapshot$/.exec(path);
    if (snapshotMatch) {
      const id = requireId(snapshotMatch[1]);
      const user = await currentUser(req);
      const { role } = await requireLedger(id, user);

      if (method === 'GET') {
        const snapshot = await store.getSnapshot(id);
        if (!snapshot) {
          send(res, 404, { error: 'snapshot_not_found' });
          return;
        }
        res.writeHead(200, {
          'Content-Type': 'application/json; charset=utf-8',
          'Content-Length': Buffer.byteLength(snapshot.body),
          'Cache-Control': 'no-store',
          ETag: `"${snapshot.etag}"`,
          'Last-Modified': new Date(snapshot.updatedAt).toUTCString(),
          'X-Snapshot-Updated-At': nowIso(snapshot.updatedAt),
          ...corsHeaders,
        });
        res.end(snapshot.body);
        return;
      }

      if (method === 'PUT') {
        if (role === 'viewer') throw new ApiError(403, 'write_forbidden');
        const raw = await readRawBody(req);
        let parsed;
        try {
          parsed = JSON.parse(raw.toString('utf8'));
        } catch {
          throw new ApiError(400, 'invalid_snapshot');
        }
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
          throw new ApiError(400, 'invalid_snapshot');
        }
        const body = JSON.stringify(parsed);
        const etag = createHash('sha256').update(body).digest('hex').slice(0, 32);
        const saved = await store.saveSnapshot(id, body, etag, clock());
        send(
          res,
          200,
          { updatedAt: nowIso(saved.updatedAt), etag: saved.etag },
          { ETag: `"${saved.etag}"` },
        );
        return;
      }
    }

    const changesMatch = /^\/api\/ledgers\/([^/]+)\/changes$/.exec(path);
    if (changesMatch) {
      const id = requireId(changesMatch[1]);
      const user = await currentUser(req);
      const { role } = await requireLedger(id, user);

      if (method === 'GET') {
        const sinceRaw = Number.parseInt(url.searchParams.get('since') ?? '0', 10);
        const since = Number.isFinite(sinceRaw) && sinceRaw > 0 ? sinceRaw : 0;
        const result = await store.changesSince(id, since);
        send(res, 200, result);
        return;
      }

      if (method === 'POST') {
        if (role === 'viewer') throw new ApiError(403, 'write_forbidden');
        const body = await readJsonBody(req);
        if (!Array.isArray(body.ops) || body.ops.length > MAX_CHANGE_OPS) {
          throw new ApiError(400, 'invalid_change_ops');
        }
        const deviceId = typeof body.deviceId === 'string'
          ? body.deviceId.slice(0, 80)
          : '';
        const ops = body.ops.map(normalizeChangeOp);
        const result = await store.appendChanges(id, ops, deviceId);
        send(res, 200, result);
        return;
      }
    }

    const ledgerMatch = /^\/api\/ledgers\/([^/]+)$/.exec(path);
    if (method === 'DELETE' && ledgerMatch) {
      const id = requireId(ledgerMatch[1]);
      const user = await currentUser(req);
      const { ledger, role } = await requireLedger(id, user);
      if (role !== 'owner' || ledger.ownerId !== user.id) {
        throw new ApiError(403, 'owner_required');
      }
      await store.deleteLedger(id);
      send(res, 204, undefined);
      return;
    }

    throw new ApiError(404, 'not_found');
  }

  async function handle(req, res) {
    try {
      await route(req, res);
    } catch (error) {
      if (error instanceof ApiError) {
        send(res, error.status, { error: error.code });
        return;
      }
      console.error('[ledgerinhand-cloud] unhandled error:', error);
      if (!res.headersSent) send(res, 500, { error: 'internal_error' });
      else res.end();
    }
  }

  return { handle };
}
