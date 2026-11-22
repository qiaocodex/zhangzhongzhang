import { randomUUID } from 'node:crypto';

const iso = (value) => new Date(value).toISOString();

// 进程内存储：用于测试与无数据库的快速试用（重启后数据清空）
export class MemoryStore {
  constructor() {
    this.users = new Map();
    this.ledgers = new Map();
    this.members = new Map();
    this.snapshots = new Map();
    this.changes = new Map();
  }

  async init() {}

  async close() {}

  async createUser({ email, passwordHash }) {
    const id = randomUUID();
    this.users.set(id, { id, email, passwordHash, createdAt: iso(Date.now()) });
    return this.users.get(id);
  }

  async findUserByEmail(email) {
    const key = email.toLowerCase();
    for (const user of this.users.values()) {
      if (user.email === key) return user;
    }
    return null;
  }

  async findUserById(id) {
    return this.users.get(id) ?? null;
  }

  async createLedger({ name, ownerId }) {
    const id = randomUUID();
    const createdAt = iso(Date.now());
    this.ledgers.set(id, { id, name, ownerId, createdAt });
    this.members.set(id, new Map([[ownerId, 'owner']]));
    return {
      id,
      name,
      ownerId,
      createdAt,
      updatedAt: createdAt,
      role: 'owner',
      snapshotUpdatedAt: null,
    };
  }

  async getLedger(id) {
    return this.ledgers.get(id) ?? null;
  }

  async listLedgersForUser(userId) {
    const result = [];
    for (const ledger of this.ledgers.values()) {
      const role = this.members.get(ledger.id)?.get(userId);
      if (!role) continue;
      const snapshot = this.snapshots.get(ledger.id);
      result.push({
        ...ledger,
        role,
        updatedAt: snapshot ? iso(snapshot.updatedAt) : ledger.createdAt,
        snapshotUpdatedAt: snapshot ? iso(snapshot.updatedAt) : null,
      });
    }
    return result.sort((a, b) => a.createdAt.localeCompare(b.createdAt));
  }

  async getMembership(ledgerId, userId) {
    const role = this.members.get(ledgerId)?.get(userId);
    return role ? { ledgerId, userId, role } : null;
  }

  async addMember({ ledgerId, userId, role }) {
    const members = this.members.get(ledgerId);
    if (!members) throw new Error('ledger_not_found');
    members.set(userId, role);
    return { ledgerId, userId, role };
  }

  async removeMember(ledgerId, userId) {
    this.members.get(ledgerId)?.delete(userId);
  }

  async listMembers(ledgerId) {
    const members = this.members.get(ledgerId) ?? new Map();
    const result = [];
    for (const [userId, role] of members) {
      const user = this.users.get(userId);
      if (user) result.push({ userId, email: user.email, role });
    }
    return result.sort((a, b) => a.role.localeCompare(b.role));
  }

  async getSnapshot(ledgerId) {
    const snapshot = this.snapshots.get(ledgerId);
    if (!snapshot) return null;
    return {
      body: snapshot.body,
      etag: snapshot.etag,
      updatedAt: new Date(snapshot.updatedAt),
    };
  }

  async saveSnapshot(ledgerId, body, etag, updatedAt) {
    const at = updatedAt ?? new Date();
    this.snapshots.set(ledgerId, { body, etag, updatedAt: at });
    return { etag, updatedAt: at };
  }

  async deleteLedger(id) {
    this.ledgers.delete(id);
    this.members.delete(id);
    this.snapshots.delete(id);
    this.changes.delete(id);
  }

  changeLog(ledgerId) {
    let log = this.changes.get(ledgerId);
    if (!log) {
      log = { seq: 0, ops: [] };
      this.changes.set(ledgerId, log);
    }
    return log;
  }

  async appendChanges(ledgerId, ops, deviceId = '') {
    const log = this.changeLog(ledgerId);
    for (const op of ops) {
      log.seq += 1;
      log.ops.push({ ...op, seq: log.seq, deviceId });
    }
    return { seq: log.seq, accepted: ops.length };
  }

  async changesSince(ledgerId, since = 0) {
    const log = this.changeLog(ledgerId);
    return {
      seq: log.seq,
      ops: log.ops.filter((op) => op.seq > since),
    };
  }
}
