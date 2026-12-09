# LedgerInHand Cloud（自托管同步服务）

完全属于你的掌中账同步服务端：Node（零框架，唯一依赖 `pg`）+ Postgres，自带 Web 管理控制台，支持多用户与多人共享账本。

## 快速开始（Docker）

```bash
cd cloud
cp .env.example .env   # 修改 .env：设置强 POSTGRES_PASSWORD 和随机 JWT_SECRET
docker compose up -d
```

> `POSTGRES_PASSWORD` 与 `JWT_SECRET` 没有默认值，未配置时 `docker compose` 会直接报错退出；
> `JWT_SECRET` 建议用 `openssl rand -hex 32` 生成。

打开 <http://localhost:8080>：

1. **注册**：邮箱 + 密码（≥8 位），注册后返回的 Bearer 令牌请妥善保存
2. **创建账本**：在「我的账本」里新建，复制账本 ID
3. **配置 App**：掌中账 → 设置 → 同步 → LedgerInHand Cloud，填入：
   - 服务地址：`http://<你的服务器>:8080`
   - 令牌：注册/登录返回的 Bearer Token
   - 账本 ID：Web 控制台里复制
4. **共享给家人朋友**：账本详情 →「成员与共享」→ 按邮箱添加，角色可选
   - `owner`：所有者，唯一可删账本/管理成员
   - `editor`：可读写（可上传快照、推送变更）
   - `viewer`：只读（快照上传、变更推送会被拒绝）

也可以不用 Docker，直接跑：`npm install && DATABASE_URL=postgres://... npm start`；不设 `DATABASE_URL` 时使用内存存储，仅适合本地试玩。

## 环境变量

| 变量 | 默认 | 说明 |
|---|---|---|
| `PORT` | `8080` | HTTP 监听端口 |
| `DATABASE_URL` | （空 → 内存存储） | Postgres 连接串（Docker 部署自动拼接） |
| `POSTGRES_DB` / `POSTGRES_USER` | `ledgerinhand` | Docker 部署的数据库名 / 用户 |
| `POSTGRES_PASSWORD` | 无（Docker 必填） | Docker 部署的数据库密码 |
| `JWT_SECRET` | 无（Docker 必填） | JWT 签名密钥；建议 `openssl rand -hex 32` 生成。直接 `npm start` 且未设置时服务端会每次启动随机生成，重启后所有登录失效 |
| `CORS_ORIGIN` | `*` | 允许的跨域来源 |

## API

| 方法与路径 | 说明 |
|---|---|
| `GET /api/health` | 健康检查 |
| `POST /api/auth/register` / `POST /api/auth/login` | 注册 / 登录，返回 `{token, user}` |
| `GET /api/me` | 当前用户 |
| `GET/POST /api/ledgers` | 账本列表 / 创建 |
| `DELETE /api/ledgers/:id` | 删除（owner） |
| `GET/POST /api/ledgers/:id/members` · `DELETE .../members/:userId` | 成员管理（owner） |
| `GET/PUT /api/ledgers/:id/snapshot` | 整本快照读/写（viewer 写入 403） |
| `GET/POST /api/ledgers/:id/changes` | 增量变更日志，`?since=<seq>` 游标拉取，单次最多 500 ops |

认证方式：`Authorization: Bearer <token>`（HS256 JWT，30 天有效）。密码 scrypt 加盐存储。非成员访问账本一律返回 404，不泄露账本存在性。

## 数据表（`db/schema.sql`，启动时自动创建）

`users` / `ledgers` / `ledger_members`（共享与角色）/ `snapshots`（快照 JSONB）/ `ledger_changes`（增量日志，`seq` 自增作为客户端游标）。

## 端到端加密

在 App 端开启「同步加密」后，上传的快照与每条变更都是 PBKDF2 + AES-GCM-256 密文——服务器数据库里只有密文，服务端管理员也无法读取账目。

## 测试

```bash
npm install
npm test
```

内置 7 组 API 测试（注册登录、权限、快照、共享角色、增量游标、CORS），基于内存存储，无需 Postgres。
