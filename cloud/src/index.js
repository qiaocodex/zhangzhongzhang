// LedgerInHand Cloud —— 自托管同步服务
//
// 环境变量：
//   PORT               服务端口（默认 8080）
//   DATABASE_URL       PostgreSQL 连接串；未设置时使用进程内存储（重启即清空）
//   JWT_SECRET         令牌签名密钥；未设置时随机生成（重启后需重新登录）
//   CORS_ORIGIN        允许跨域来源（默认 *，便于 Flutter Web 直接访问）
//
// 启动：node src/index.js

import { createServer } from 'node:http';
import { randomBytes } from 'node:crypto';

import { createApp } from './app.js';
import { MemoryStore } from './store.memory.js';
import { PostgresStore } from './store.postgres.js';

const port = Number(process.env.PORT ?? 8080);
const databaseUrl = (process.env.DATABASE_URL ?? '').trim();

let jwtSecret = (process.env.JWT_SECRET ?? '').trim();
if (!jwtSecret) {
  jwtSecret = randomBytes(32).toString('hex');
  console.warn(
    '[ledgerinhand-cloud] JWT_SECRET 未设置，已生成临时密钥；重启后所有登录态失效。',
  );
}

const store = databaseUrl
  ? await PostgresStore.connect(databaseUrl)
  : new MemoryStore();

if (!databaseUrl) {
  console.warn(
    '[ledgerinhand-cloud] 未设置 DATABASE_URL，使用内存存储（重启后数据清空）。',
  );
}

const app = createApp({
  store,
  jwtSecret,
  webIndexPath: new URL('../web/index.html', import.meta.url),
  corsOrigin: (process.env.CORS_ORIGIN ?? '*').trim() || '*',
});

const server = createServer(app.handle);

server.listen(port, () => {
  console.log(`[ledgerinhand-cloud] listening on http://0.0.0.0:${port}`);
});

async function shutdown(signal) {
  console.log(`[ledgerinhand-cloud] ${signal} received, shutting down`);
  server.close(async () => {
    await store.close?.();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 5000).unref();
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
