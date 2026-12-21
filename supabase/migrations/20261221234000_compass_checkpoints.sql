-- Optional, explicit encrypted checkpoints. No copies or changes to existing rows.
create table public.compass_checkpoints (
 user_id uuid not null references auth.users(id) on delete cascade,
 slot smallint not null check(slot between 1 and 3),
 revision bigint not null check(revision>0),
 ciphertext text not null check(octet_length(ciphertext) between 1 and 8000000),
 nonce text not null check(octet_length(nonce) between 1 and 256),
 created_at timestamptz not null default now(),
 primary key(user_id,slot)
);
alter table public.compass_checkpoints enable row level security;
revoke all on public.compass_checkpoints from public,anon,authenticated;
grant select,delete,insert(user_id,slot,revision,ciphertext,nonce) on public.compass_checkpoints to authenticated;
create policy own_checkpoints on public.compass_checkpoints for all to authenticated
 using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);

grant update(run_at,repeat_minutes) on public.compass_jobs to authenticated;
create policy edit_queued on public.compass_jobs for update to authenticated
 using ((select auth.uid())=user_id and status='queued')
 with check ((select auth.uid())=user_id and status='queued' and run_at>now());
