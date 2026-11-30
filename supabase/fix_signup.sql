-- =============================================================================
-- Daily Basket — fix "Database error saving new user" on sign-up.
-- Run in Supabase → SQL Editor. Safe to run again.
--
-- Every sign-up runs handle_new_user(), which creates the user's profile row.
-- If that insert fails for any reason, Supabase rejects the whole sign-up
-- with "Database error saving new user". From now on a failed profile insert
-- never blocks the sign-up: it is written to the Postgres logs instead
-- (Dashboard → Logs → Postgres, search "handle_new_user"), and the profile is
-- created later by ensure_my_profile() when the user signs in.
-- =============================================================================

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(new.raw_user_meta_data->>'phone', ''), '[^0-9]', '', 'g');
begin
  if v_phone = '' or length(v_phone) > 11 then
    v_phone := null;
  end if;
  begin
    insert into public.profiles (id, full_name, phone, address, role)
    values (new.id,
            nullif(left(trim(new.raw_user_meta_data->>'full_name'), 100), ''),
            v_phone,
            nullif(trim(new.raw_user_meta_data->>'address'), ''),
            'customer')
    on conflict (id) do nothing;
  exception when others then
    raise warning 'handle_new_user: profile for % not created: % (SQLSTATE %)',
      new.id, sqlerrm, sqlstate;
  end;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Creates the signed-in user's profile if sign-up couldn't. The app calls it
-- after every sign-in; it does nothing when the profile already exists.
create or replace function public.ensure_my_profile()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_meta  jsonb;
  v_phone text;
begin
  if auth.uid() is null then
    return;
  end if;
  select raw_user_meta_data into v_meta from auth.users where id = auth.uid();
  v_phone := regexp_replace(coalesce(v_meta->>'phone', ''), '[^0-9]', '', 'g');
  if v_phone = '' or length(v_phone) > 11 then
    v_phone := null;
  end if;
  insert into public.profiles (id, full_name, phone, role)
  values (auth.uid(), nullif(left(trim(v_meta->>'full_name'), 100), ''), v_phone, 'customer')
  on conflict (id) do nothing;
end $$;

revoke all on function public.ensure_my_profile() from public, anon;
grant execute on function public.ensure_my_profile() to authenticated;

-- Diagnostics: everything that runs when a user signs up. Expect exactly one
-- row (on_auth_user_created → handle_new_user). Any other row is a trigger
-- added outside these files and may be what breaks sign-up.
select t.tgname as trigger_name, n.nspname || '.' || p.proname as runs_function
  from pg_trigger t
  join pg_proc p on p.oid = t.tgfoid
  join pg_namespace n on n.oid = p.pronamespace
 where t.tgrelid = 'auth.users'::regclass
   and not t.tgisinternal;
