create table public.compass_snapshots (
 user_id uuid primary key references auth.users(id) on delete cascade,
 revision bigint not null default 1 check(revision>0),
 ciphertext text not null check(length(ciphertext) between 1 and 8000000),
 nonce text not null check(length(nonce) between 1 and 256),
 updated_at timestamptz not null default now()
);
alter table public.compass_snapshots enable row level security;
revoke all on public.compass_snapshots from anon, authenticated;
grant select,insert,update,delete on public.compass_snapshots to authenticated;
create policy snapshot_owner on public.compass_snapshots for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create table public.compass_jobs (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 kind text not null check(kind in ('briefing','reminder','review')),
 run_at timestamptz not null,
 status text not null default 'queued' check(status in ('queued','cancelled','completed','failed')),
 created_at timestamptz not null default now()
);
alter table public.compass_jobs enable row level security;
revoke all on public.compass_jobs from anon,authenticated;
grant select,insert,delete on public.compass_jobs to authenticated;
create policy jobs_read on public.compass_jobs for select to authenticated using ((select auth.uid())=user_id);
create policy jobs_insert on public.compass_jobs for insert to authenticated with check ((select auth.uid())=user_id and status='queued');
create policy jobs_delete on public.compass_jobs for delete to authenticated using ((select auth.uid())=user_id and status='queued');
create index compass_jobs_owner_due on public.compass_jobs(user_id,run_at);
create index compass_jobs_due on public.compass_jobs(run_at) where status='queued';
