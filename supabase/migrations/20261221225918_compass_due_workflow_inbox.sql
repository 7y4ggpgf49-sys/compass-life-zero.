create extension if not exists pg_cron;
create table public.compass_inbox (
 job_id uuid primary key references public.compass_jobs(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 kind text not null check(kind in ('reminder','briefing','review')),
 created_at timestamptz not null default now(),
 read_at timestamptz
);
alter table public.compass_inbox enable row level security;
revoke all on public.compass_inbox from public,anon,authenticated;
grant select,update(read_at) on public.compass_inbox to authenticated;
create policy inbox_read on public.compass_inbox for select to authenticated using ((select auth.uid())=user_id);
create policy inbox_ack on public.compass_inbox for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create index compass_inbox_owner on public.compass_inbox(user_id,created_at desc);
select cron.schedule('compass-due-inbox','*/5 * * * *',$job$
with due as (select id,user_id,kind from public.compass_jobs where status='queued' and run_at<=now() order by run_at limit 100 for update skip locked),
 delivered as (insert into public.compass_inbox(job_id,user_id,kind) select id,user_id,kind from due on conflict(job_id) do nothing returning job_id)
update public.compass_jobs set status='completed' where id in (select job_id from delivered);
$job$);
