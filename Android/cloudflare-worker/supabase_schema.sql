-- Drift Bidirectional Buddy Schedule Sync Schema for Supabase Postgres
-- Run this SQL in Supabase SQL Editor.

create table if not exists public.drift_sync_channels (
    sync_code text primary key,
    status text not null default 'pending' check (status in ('pending', 'paired')),
    initiator_device_id text not null,
    initiator_schedule jsonb,
    initiator_updated_at bigint not null default 0,
    joiner_device_id text,
    joiner_schedule jsonb,
    joiner_updated_at bigint not null default 0,
    write_token text,
    created_at timestamptz not null default now(),
    expires_at timestamptz not null default (now() + interval '180 days')
);

create index if not exists idx_drift_sync_channels_expires_at
    on public.drift_sync_channels (expires_at);

create table if not exists public.drift_invite_codes (
    invite_code text primary key,
    sync_code text not null references public.drift_sync_channels(sync_code) on delete cascade,
    created_at timestamptz not null default now(),
    expires_at timestamptz not null default (now() + interval '24 hours')
);

create index if not exists idx_drift_invite_codes_expires_at
    on public.drift_invite_codes (expires_at);

-- Enable Row Level Security (Cloudflare Worker uses service_role key)
alter table public.drift_sync_channels enable row level security;
alter table public.drift_invite_codes enable row level security;
