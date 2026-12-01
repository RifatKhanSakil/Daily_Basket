-- supabase/storage_upload_fix.sql
--
-- Fixes "Storage: database error, code: 42P13" when an Inventory Manager or
-- Admin uploads a product photo. 42P13 (invalid_function_definition) came from
-- the role-check functions that the storage upload policy calls. They are
-- rebuilt here in PL/pgSQL with an explicit text cast, and the
-- product-images policies are re-created.
--
-- Safe to run more than once. Paste into Supabase > SQL Editor > Run.

create or replace function public.current_app_role()
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_role text;
begin
  if auth.uid() is null then
    return 'anon';
  end if;
  select p.role::text into v_role from public.profiles p where p.id = auth.uid();
  return coalesce(v_role, 'customer');
end;
$$;

create or replace function public.is_staff()
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return public.current_app_role() in ('inventory_manager', 'admin');
end;
$$;

create or replace function public.is_admin()
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return public.current_app_role() = 'admin';
end;
$$;

create or replace function public.is_delivery()
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return public.current_app_role() = 'delivery';
end;
$$;

grant execute on function public.current_app_role() to anon, authenticated;
grant execute on function public.is_staff()         to anon, authenticated;
grant execute on function public.is_admin()         to anon, authenticated;
grant execute on function public.is_delivery()      to anon, authenticated;

-- Product image bucket and its policies.
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do update set public = true;

drop policy if exists "daily_basket_images_read"   on storage.objects;
drop policy if exists "daily_basket_images_insert" on storage.objects;
drop policy if exists "daily_basket_images_update" on storage.objects;
drop policy if exists "daily_basket_images_delete" on storage.objects;
-- Leftover dashboard-made policy. Its check calls a broken function, and since
-- Postgres evaluates every INSERT policy, it made all uploads fail with 42P13.
-- daily_basket_images_insert below already covers staff uploads.
drop policy if exists "product_images_staff_upload" on storage.objects;

create policy "daily_basket_images_read" on storage.objects for select
  using (bucket_id = 'product-images');
create policy "daily_basket_images_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and public.is_staff());
create policy "daily_basket_images_update" on storage.objects for update to authenticated
  using (bucket_id = 'product-images' and public.is_staff())
  with check (bucket_id = 'product-images' and public.is_staff());
create policy "daily_basket_images_delete" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and public.is_staff());

-- Shows every policy on storage.objects. Only the four daily_basket_images_*
-- policies should be listed; any other one (e.g. made in the dashboard) can
-- also break uploads and is worth deleting.
select policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'storage' and tablename = 'objects'
order by policyname;
