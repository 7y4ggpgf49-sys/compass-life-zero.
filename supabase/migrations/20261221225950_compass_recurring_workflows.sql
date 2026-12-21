alter table public.compass_jobs add column repeat_minutes integer not null default 0 check(repeat_minutes in (0,1440,10080));
alter table public.compass_jobs add column series_id uuid not null default gen_random_uuid();
create index compass_jobs_series on public.compass_jobs(user_id,series_id);
select cron.schedule('compass-due-inbox','*/5 * * * *',$job$
with due as (select id,user_id,kind,run_at,repeat_minutes,series_id from public.compass_jobs where status='queued' and run_at<=now() order by run_at limit 100 for update skip locked),
 delivered as (insert into public.compass_inbox(job_id,user_id,kind) select id,user_id,kind from due on conflict(job_id) do nothing returning job_id),
 finished as (update public.compass_jobs set status='completed' where id in (select job_id from delivered) returning id),
 recurring as (insert into public.compass_jobs(user_id,kind,run_at,repeat_minutes,series_id) select d.user_id,d.kind,d.run_at + make_interval(mins=>d.repeat_minutes)*(floor(extract(epoch from (now()-d.run_at))/(60*d.repeat_minutes))+1)::integer,d.repeat_minutes,d.series_id from due d join finished f on f.id=d.id where d.repeat_minutes>0 returning id)
select count(*) from recurring;
$job$);
