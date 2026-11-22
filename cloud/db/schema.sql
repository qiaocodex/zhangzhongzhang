create extension if not exists pgcrypto;

create table if not exists users (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  password_hash text not null,
  created_at timestamptz not null default now()
);

create table if not exists ledgers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid not null references users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists ledger_members (
  ledger_id uuid not null references ledgers (id) on delete cascade,
  user_id uuid not null references users (id) on delete cascade,
  role text not null check (role in ('owner', 'editor', 'viewer')),
  created_at timestamptz not null default now(),
  primary key (ledger_id, user_id)
);

create table if not exists snapshots (
  ledger_id uuid primary key references ledgers (id) on delete cascade,
  body jsonb not null,
  etag text not null,
  updated_at timestamptz not null default now()
);

create index if not exists ledger_members_user_idx on ledger_members (user_id);

-- 增量同步：按账本追加的变更日志，seq 作为客户端游标
create table if not exists ledger_changes (
  seq bigint generated always as identity primary key,
  ledger_id uuid not null references ledgers (id) on delete cascade,
  entity text not null,
  entity_id text not null,
  op text not null check (op in ('put', 'delete')),
  payload jsonb,
  updated_at timestamptz not null,
  device_id text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists ledger_changes_cursor_idx on ledger_changes (ledger_id, seq);
