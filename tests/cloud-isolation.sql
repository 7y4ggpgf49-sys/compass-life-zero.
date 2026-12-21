begin;
select set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
insert into auth.users(id) values(auth.uid());
set local role authenticated;
insert into public.compass_checkpoints(user_id,slot,revision,ciphertext,nonce) values(auth.uid(),1,1,'test','iv');
insert into public.compass_jobs(user_id,kind,run_at) values(auth.uid(),'review',now()+interval '1 day');
do $$begin
 update public.compass_jobs set repeat_minutes=1440,zone='America/Chicago',priority=2;
 if not found or (select count(*) from public.compass_checkpoints)<>1 then raise exception 'Owner access failed'; end if;
 perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
 if exists(select from public.compass_checkpoints) or exists(select from public.compass_jobs) then raise exception 'Isolation failed'; end if;
 update public.compass_jobs set repeat_minutes=0;
 if found then raise exception 'Cross-account edit'; end if;
 delete from public.compass_checkpoints;
 if found then raise exception 'Cross-account delete'; end if;
end$$;
select 'owner edit and cross-account isolation passed' as result;
rollback;
