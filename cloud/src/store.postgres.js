import { readFile } from 'node:fs/promises';

const iso = (value) => new Date(value).toISOString();

// PostgreSQL 存储：容器启动时自动执行 db/schema.sql（幂等）
export class PostgresStore {
  constructor(pool) {
    this.pool = pool;
  }

  static async connect(connectionString) {
    const { default: pg } = await import('pg');
    const pool = new pg.Pool({ connectionString, max: 10 });
    const store = new PostgresStore(pool);
    await store.init();
    return store;
  }

  async init() {
    const schema = await readFile(new URL('../db/schema.sql', import.meta.url), 'utf8');
    await this.pool.query(schema);
  }

  async close() {
    await this.pool.end();
  }

  async createUser({ email, passwordHash }) {
    const { rows } = await this.pool.query(
      `insert into users (email, password_hash) values ($1, $2)
       returning id, email, password_hash, created_at`,
      [email, passwordHash],
    );
    return mapUser(rows[0]);
  }

  async findUserByEmail(email) {
    const { rows } = await this.pool.query(
      'select id, email, password_hash, created_at from users where email = $1',
      [email.toLowerCase()],
    );
    return rows[0] ? mapUser(rows[0]) : null;
  }

  async findUserById(id) {
    const { rows } = await this.pool.query(
      'select id, email, password_hash, created_at from users where id = $1',
      [id],
    );
    return rows[0] ? mapUser(rows[0]) : null;
  }

  async createLedger({ name, ownerId }) {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      const { rows } = await client.query(
        `insert into ledgers (name, owner_id) values ($1, $2)
         returning id, name, owner_id, created_at`,
        [name, ownerId],
      );
      await client.query(
        `insert into ledger_members (ledger_id, user_id, role) values ($1, $2, 'owner')`,
        [rows[0].id, ownerId],
      );
      await client.query('commit');
      const row = rows[0];
      return {
        id: row.id,
        name: row.name,
        ownerId: row.owner_id,
        createdAt: iso(row.created_at),
        updatedAt: iso(row.created_at),
        role: 'owner',
        snapshotUpdatedAt: null,
      };
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  async getLedger(id) {
    const { rows } = await this.pool.query(
      'select id, name, owner_id, created_at from ledgers where id = $1',
      [id],
    );
    if (!rows[0]) return null;
    return {
      id: rows[0].id,
      name: rows[0].name,
      ownerId: rows[0].owner_id,
      createdAt: iso(rows[0].created_at),
    };
  }

  async listLedgersForUser(userId) {
    const { rows } = await this.pool.query(
      `select l.id, l.name, l.owner_id, l.created_at,
              m.role, s.updated_at as snapshot_updated_at
         from ledgers l
         join ledger_members m on m.ledger_id = l.id
         left join snapshots s on s.ledger_id = l.id
        where m.user_id = $1
        order by l.created_at asc`,
      [userId],
    );
    return rows.map((row) => ({
      id: row.id,
      name: row.name,
      ownerId: row.owner_id,
      role: row.role,
      createdAt: iso(row.created_at),
      updatedAt: row.snapshot_updated_at ? iso(row.snapshot_updated_at) : iso(row.created_at),
      snapshotUpdatedAt: row.snapshot_updated_at ? iso(row.snapshot_updated_at) : null,
    }));
  }

  async getMembership(ledgerId, userId) {
    const { rows } = await this.pool.query(
      'select ledger_id, user_id, role from ledger_members where ledger_id = $1 and user_id = $2',
      [ledgerId, userId],
    );
    if (!rows[0]) return null;
    return { ledgerId: rows[0].ledger_id, userId: rows[0].user_id, role: rows[0].role };
  }

  async addMember({ ledgerId, userId, role }) {
    await this.pool.query(
      `insert into ledger_members (ledger_id, user_id, role) values ($1, $2, $3)
       on conflict (ledger_id, user_id) do update set role = excluded.role`,
      [ledgerId, userId, role],
    );
    return { ledgerId, userId, role };
  }

  async removeMember(ledgerId, userId) {
    await this.pool.query(
      'delete from ledger_members where ledger_id = $1 and user_id = $2',
      [ledgerId, userId],
    );
  }

  async listMembers(ledgerId) {
    const { rows } = await this.pool.query(
      `select m.user_id, u.email, m.role
         from ledger_members m
         join users u on u.id = m.user_id
        where m.ledger_id = $1
        order by case m.role when 'owner' then 0 when 'editor' then 1 else 2 end, u.email`,
      [ledgerId],
    );
    return rows.map((row) => ({ userId: row.user_id, email: row.email, role: row.role }));
  }

  async getSnapshot(ledgerId) {
    const { rows } = await this.pool.query(
      'select body, etag, updated_at from snapshots where ledger_id = $1',
      [ledgerId],
    );
    if (!rows[0]) return null;
    return {
      body: JSON.stringify(rows[0].body),
      etag: rows[0].etag,
      updatedAt: new Date(rows[0].updated_at),
    };
  }

  async saveSnapshot(ledgerId, body, etag, updatedAt) {
    const at = updatedAt ?? new Date();
    const { rows } = await this.pool.query(
      `insert into snapshots (ledger_id, body, etag, updated_at) values ($1, $2::jsonb, $3, $4)
       on conflict (ledger_id) do update
         set body = excluded.body, etag = excluded.etag, updated_at = excluded.updated_at
       returning etag, updated_at`,
      [ledgerId, body, etag, at],
    );
    return { etag: rows[0].etag, updatedAt: new Date(rows[0].updated_at) };
  }

  async deleteLedger(id) {
    await this.pool.query('delete from ledgers where id = $1', [id]);
  }

  async appendChanges(ledgerId, ops, deviceId = '') {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      let seq = 0;
      for (const op of ops) {
        const { rows } = await client.query(
          `insert into ledger_changes
             (ledger_id, entity, entity_id, op, payload, updated_at, device_id)
           values ($1, $2, $3, $4, $5::jsonb, $6, $7)
           returning seq`,
          [
            ledgerId,
            op.entity,
            op.id,
            op.op,
            op.payload === null ? null : JSON.stringify(op.payload),
            op.updatedAt,
            deviceId,
          ],
        );
        seq = Number(rows[0].seq);
      }
      await client.query('commit');
      if (seq === 0) {
        const current = await this.changesSince(ledgerId, Number.MAX_SAFE_INTEGER);
        seq = current.seq;
      }
      return { seq, accepted: ops.length };
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  async changesSince(ledgerId, since = 0) {
    const [head, result] = await Promise.all([
      this.pool.query(
        'select coalesce(max(seq), 0) as seq from ledger_changes where ledger_id = $1',
        [ledgerId],
      ),
      this.pool.query(
        `select seq, entity, entity_id, op, payload, updated_at, device_id
           from ledger_changes where ledger_id = $1 and seq > $2 order by seq asc`,
        [ledgerId, since],
      ),
    ]);
    return {
      seq: Number(head.rows[0].seq),
      ops: result.rows.map((row) => ({
        seq: Number(row.seq),
        entity: row.entity,
        id: row.entity_id,
        op: row.op,
        payload: row.payload ?? null,
        updatedAt: iso(row.updated_at),
        deviceId: row.device_id,
      })),
    };
  }
}

function mapUser(row) {
  return {
    id: row.id,
    email: row.email,
    passwordHash: row.password_hash,
    createdAt: iso(row.created_at),
  };
}
