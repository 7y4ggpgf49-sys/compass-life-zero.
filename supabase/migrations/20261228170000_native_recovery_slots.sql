-- The native recovery format is independent of browser vaults.
create table public.compass_native_slots (
  user_id uuid not null references auth.users(id) on delete cascade,
  slot smallint not null check(slot between 1 and 3),
  revision uuid not null default gen_random_uuid(),
  ciphertext text not null check(octet_length(ciphertext) between 40 and 8000000),
  primary key(user_id,slot)
);
alter table public.compass_native_slots enable row level security;
revoke all on public.compass_native_slots from public, anon, authenticated;
grant select, insert, delete, update(ciphertext,revision) on public.compass_native_slots to authenticated;
create policy own_native_recovery on public.compass_native_slots for all to authenticated
 using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
