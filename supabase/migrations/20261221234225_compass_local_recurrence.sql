-- Null timezone retains the original fixed interval behavior.
alter table public.compass_jobs
 add column zone text check (octet_length(zone) between 1 and 80),
 add column priority smallint not null default 1 check(priority between 0 and 2);
grant update(zone,priority) on public.compass_jobs to authenticated;
create function public.compass_valid_zone() returns trigger
language plpgsql security invoker set search_path='' as $$
begin
 if new.zone is not null and not exists(select from pg_catalog.pg_timezone_names where name=new.zone)
 then raise exception 'Unknown timezone'; end if;
 if not isfinite(new.run_at) or new.run_at < timestamptz '1900-01-01 UTC' or new.run_at > timestamptz '9999-12-31 UTC'
 then raise exception 'Unsupported timestamp'; end if;
 return new;
end $$;
revoke execute on function public.compass_valid_zone() from public,anon,authenticated;
create trigger validate_compass_zone before insert or update of zone,run_at on public.compass_jobs
 for each row execute function public.compass_valid_zone();

create function public.compass_next_run(due timestamptz,minutes integer,zone_name text,as_of timestamptz)
returns timestamptz language plpgsql stable security invoker set search_path='' as $$
declare
 z text:=coalesce(zone_name,'UTC');
 local_due timestamp:=due at time zone z;
 stride interval:=make_interval(mins=>minutes);
 jumps integer;
 candidate timestamptz;
begin
 if minutes not in (1440,10080) or minutes is null or not isfinite(due) then return null; end if;
 jumps:=greatest(1,floor(extract(epoch from ((as_of at time zone z)-local_due))/(60*minutes))::integer);
 candidate:=(local_due+stride*jumps) at time zone z;
 if candidate<=as_of then candidate:=(local_due+stride*(jumps+1)) at time zone z; end if;
 return candidate;
end $$;
revoke execute on function public.compass_next_run(timestamptz,integer,text,timestamptz) from public,anon,authenticated;
select cron.schedule('compass-due-inbox','*/5 * * * *',$job$
with due as (
 select id,user_id,kind,run_at,repeat_minutes,series_id,zone,priority from public.compass_jobs
 where status='queued' and run_at<=now()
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
$job$);
