begin;
do $$begin
 if public.compass_next_run('2027-03-13 15:00Z',1440,'America/Chicago','2027-03-13 15:01Z') is distinct from timestamptz '2027-03-14 14:00Z'
 or public.compass_next_run('2027-11-06 14:00Z',1440,'America/Chicago','2027-11-06 14:01Z') is distinct from timestamptz '2027-11-07 15:00Z'
 or public.compass_next_run('2027-03-13 15:00Z',1440,null,'2027-03-13 15:01Z') is distinct from timestamptz '2027-03-14 15:00Z'
 or public.compass_next_run('2027-03-13 15:00Z',10080,'America/Chicago','2027-03-27 15:01Z') is distinct from timestamptz '2027-04-03 14:00Z'
 then raise exception 'Recurrence mismatch'; end if;
end$$;
select 'schedule checks passed' as result;
rollback;
