-- =============================================================================
-- Daily Basket — customer profile: date of birth, gender, blood group,
-- permanent address and a profile picture.
-- Run once in Supabase → SQL Editor. Safe to run again.
--
--  * profiles already holds full_name, phone (contact number) and address
--    (present / delivery address). This adds the rest.
--  * Profile pictures live in the public "avatars" bucket, one folder per
--    user ("<user id>/avatar-….jpg"). A user can only add, replace or delete
--    files in their own folder; anyone can view them.
-- =============================================================================

alter table public.profiles add column if not exists date_of_birth     date;
alter table public.profiles add column if not exists gender            text;
alter table public.profiles add column if not exists blood_group       text;
alter table public.profiles add column if not exists permanent_address text;
alter table public.profiles add column if not exists avatar_url        text;

alter table public.profiles drop constraint if exists profiles_gender_check;
alter table public.profiles add constraint profiles_gender_check
  check (gender is null or gender in ('male','female','other'));
alter table public.profiles drop constraint if exists profiles_blood_group_check;
alter table public.profiles add constraint profiles_blood_group_check
  check (blood_group is null or blood_group in ('A+','A-','B+','B-','AB+','AB-','O+','O-'));
alter table public.profiles drop constraint if exists profiles_dob_check;
alter table public.profiles add constraint profiles_dob_check
  check (date_of_birth is null or date_of_birth >= date '1900-01-01');

-- Profile pictures ---------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do update set public = true;

drop policy if exists "daily_basket_avatars_read"   on storage.objects;
drop policy if exists "daily_basket_avatars_insert" on storage.objects;
drop policy if exists "daily_basket_avatars_update" on storage.objects;
drop policy if exists "daily_basket_avatars_delete" on storage.objects;

create policy "daily_basket_avatars_read" on storage.objects for select
  using (bucket_id = 'avatars');
create policy "daily_basket_avatars_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "daily_basket_avatars_update" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "daily_basket_avatars_delete" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
