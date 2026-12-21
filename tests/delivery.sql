begin;
select set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
insert into auth.users(id) values(auth.uid());
insert into public.compass_jobs(user_id,kind,run_at,zone,priority,repeat_minutes)
values(auth.uid(),'briefing',now()-interval '2 days','America/Chicago',2,1440);

with due as (
 select id,user_id,kind,run_at,repeat_minutes,series_id,zone,priority from public.compass_jobs
 where user_id=auth.uid() and status='queued' and run_at<=now()
 order by priority desc,run_at,id limit 100 for update skip locked
), delivered as (
 insert into public.compass_inbox(job_id,user_id,kind) select id,user_id,kind from due
 on conflict(job_id) do nothing returning job_id
), finished as (
 update public.compass_jobs set status='completed' where id in (select job_id from delivered) returning id
)
insert into public.compass_jobs(user_id,kind,run_at,repeat_minutes,series_id,zone,priority)
 select d.user_id,d.kind,public.compass_next_run(d.run_at,d.repeat_minutes,d.zone,now()),d.repeat_minutes,d.series_id,d.zone,d.priority
 from due d join finished f on f.id=d.id where d.repeat_minutes>0 and isfinite(d.run_at);

set local role authenticated;
select (select count(*) from public.compass_inbox) as delivered,
(select count(*) from public.compass_jobs where status='queued' and priority=2 and zone='America/Chicago' and run_at>now()) as rescheduled;
rollback;
