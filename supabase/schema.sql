-- =============================================================================
-- Daily Basket — complete Supabase backend
-- Paste this whole file into Supabase Dashboard → SQL Editor → Run.
-- It is idempotent: safe to run again, and it upgrades the earlier draft schema
-- (e.g. products.stock_qty / discount_price) in place without deleting data.
-- =============================================================================

create extension if not exists pgcrypto;

-- -----------------------------------------------------------------------------
-- 0. Clean up previous versions of policies / triggers / checks / functions
-- -----------------------------------------------------------------------------
do $$
declare
  r record;
  t text[] := array['profiles','categories','products','promotions','orders','order_items'];
begin
  for r in select schemaname, tablename, policyname from pg_policies
           where schemaname = 'public' and tablename = any(t) loop
    execute format('drop policy if exists %I on %I.%I', r.policyname, r.schemaname, r.tablename);
  end loop;

  for r in select c.relname, tg.tgname
           from pg_trigger tg
           join pg_class c on c.oid = tg.tgrelid
           join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and not tg.tgisinternal and c.relname = any(t) loop
    execute format('drop trigger if exists %I on public.%I', r.tgname, r.relname);
  end loop;

  for r in select c.relname, con.conname
           from pg_constraint con
           join pg_class c on c.oid = con.conrelid
           join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and con.contype = 'c' and c.relname = any(t) loop
    execute format('alter table public.%I drop constraint if exists %I', r.relname, r.conname);
  end loop;

  for r in select p.oid::regprocedure as sig
           from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in (
             'place_order','add_items_to_order','cancel_order','recalc_order_totals',
             '_add_order_lines','get_active_flat_discount','get_weekly_revenue_comparison',
             'current_app_role','is_staff','is_admin','handle_new_user',
             'trg_restore_stock_on_order_cancel_fn','trg_enforce_order_lifecycle_fn',
             'trg_guard_order_items_insert_fn','trg_guard_product_changes_fn',
             'trg_protect_profile_role_fn') loop
    execute format('drop function if exists %s cascade', r.sig);
  end loop;
end $$;

drop trigger if exists on_auth_user_created on auth.users;

-- Enum-typed legacy columns → text (so CHECK constraints below can apply)
do $$
declare r record;
begin
  for r in select table_name, column_name from information_schema.columns
           where table_schema = 'public' and data_type = 'USER-DEFINED'
             and (table_name, column_name) in
                 (('profiles','role'),('orders','status'),('orders','payment_method')) loop
    execute format('alter table public.%I alter column %I drop default', r.table_name, r.column_name);
    execute format('alter table public.%I alter column %I type text using %I::text',
                   r.table_name, r.column_name, r.column_name);
  end loop;
end $$;

-- Legacy ids must be uuid
do $$
declare r record;
begin
  for r in select table_name, data_type from information_schema.columns
           where table_schema = 'public' and column_name = 'id'
             and table_name in ('categories','products','orders','order_items','promotions')
             and data_type <> 'uuid' loop
    raise exception 'Table public.% has a non-uuid id column (%). Drop the old Daily Basket tables (see README) and run this script again.',
      r.table_name, r.data_type;
  end loop;
end $$;

-- -----------------------------------------------------------------------------
-- 1. Tables
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade
);
alter table public.profiles add column if not exists full_name  text;
alter table public.profiles add column if not exists phone      text;
alter table public.profiles add column if not exists address    text;
alter table public.profiles add column if not exists role       text not null default 'customer';
alter table public.profiles add column if not exists created_at timestamptz not null default now();
-- Date of birth, gender, blood group, permanent address and profile picture
-- are added by supabase/profile.sql.
alter table public.profiles alter column role set default 'customer';

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null
);
alter table public.categories add column if not exists created_at timestamptz not null default now();
alter table public.categories add column if not exists parent_id uuid references public.categories(id) on delete restrict;
alter table public.categories add column if not exists sort_order integer not null default 0;
create index if not exists categories_parent_idx on public.categories(parent_id);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null
);
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema='public'
               and table_name='products' and column_name='stock_qty')
     and not exists (select 1 from information_schema.columns where table_schema='public'
               and table_name='products' and column_name='stock_quantity') then
    alter table public.products rename column stock_qty to stock_quantity;
  end if;
end $$;
alter table public.products add column if not exists description      text;
alter table public.products add column if not exists category_id      uuid references public.categories(id) on delete set null;
alter table public.products add column if not exists price            numeric(10,2) not null default 0;
alter table public.products add column if not exists discount_percent numeric(5,2)  not null default 0;
alter table public.products add column if not exists stock_quantity   integer       not null default 0;
alter table public.products add column if not exists is_available     boolean       not null default true;
alter table public.products add column if not exists image_url        text;
alter table public.products add column if not exists created_at       timestamptz   not null default now();
alter table public.products add column if not exists updated_at       timestamptz   not null default now();
-- Sold per piece, or by weight (price per kg, stock in GRAMS, pack sizes in grams)
alter table public.products add column if not exists unit_type        text          not null default 'piece';
alter table public.products add column if not exists pack_sizes_g     integer[]     not null default '{}';
alter table public.products add column if not exists unit_label       text;
-- Convert the old fixed "discount_price" into a percentage discount
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema='public'
               and table_name='products' and column_name='discount_price') then
    execute $q$
      update public.products
         set discount_percent = round((1 - discount_price / price) * 100, 2)
       where discount_price is not null and price > 0 and discount_price < price
         and coalesce(discount_percent, 0) = 0 $q$;
  end if;
end $$;

create table if not exists public.promotions (
  id uuid primary key default gen_random_uuid()
);
alter table public.promotions add column if not exists title                 text not null default 'Special offer';
alter table public.promotions add column if not exists flat_discount_percent numeric(5,2) not null default 0;
alter table public.promotions add column if not exists is_active             boolean not null default false;
alter table public.promotions add column if not exists starts_at             timestamptz;
alter table public.promotions add column if not exists ends_at               timestamptz;
alter table public.promotions add column if not exists created_at            timestamptz not null default now();

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade
);
alter table public.orders add column if not exists invoice_no             bigint generated by default as identity;
alter table public.orders add column if not exists customer_name          text;
alter table public.orders add column if not exists phone                  text;
alter table public.orders add column if not exists delivery_address       text;
alter table public.orders add column if not exists payment_method         text not null default 'cod';
alter table public.orders add column if not exists status                 text not null default 'pending';
alter table public.orders add column if not exists items_total            numeric(12,2) not null default 0;
alter table public.orders add column if not exists product_discount_total numeric(12,2) not null default 0;
alter table public.orders add column if not exists subtotal               numeric(12,2) not null default 0;
alter table public.orders add column if not exists flat_discount_percent  numeric(5,2)  not null default 0;
alter table public.orders add column if not exists flat_discount_amount   numeric(12,2) not null default 0;
alter table public.orders add column if not exists delivery_fee           numeric(12,2) not null default 0;
alter table public.orders add column if not exists total_amount           numeric(12,2) not null default 0;
alter table public.orders add column if not exists created_at             timestamptz not null default now();
alter table public.orders add column if not exists updated_at             timestamptz not null default now();
alter table public.orders add column if not exists confirmed_at           timestamptz;
alter table public.orders add column if not exists packed_at              timestamptz;
alter table public.orders add column if not exists out_for_delivery_at    timestamptz;
alter table public.orders add column if not exists delivered_at           timestamptz;
alter table public.orders add column if not exists cancelled_at           timestamptz;
alter table public.orders add column if not exists cancelled_by           uuid;
alter table public.orders add column if not exists paid_amount            numeric(12,2) not null default 0;
alter table public.orders add column if not exists paid_at                timestamptz;
alter table public.orders alter column status set default 'pending';
alter table public.orders alter column payment_method set default 'cod';
create unique index if not exists orders_invoice_no_key on public.orders(invoice_no);
create index if not exists orders_customer_idx on public.orders(customer_id, created_at desc);
create index if not exists orders_status_idx on public.orders(status);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade
);
alter table public.order_items add column if not exists product_id               uuid references public.products(id) on delete set null;
alter table public.order_items add column if not exists product_name             text;
alter table public.order_items add column if not exists unit_price               numeric(10,2) not null default 0;
alter table public.order_items add column if not exists discount_percent         numeric(5,2)  not null default 0;
alter table public.order_items add column if not exists discounted_unit_price    numeric(10,2) not null default 0;
alter table public.order_items add column if not exists quantity                 integer not null default 1;
alter table public.order_items add column if not exists line_total               numeric(12,2) not null default 0;
alter table public.order_items add column if not exists added_after_confirmation boolean not null default false;
alter table public.order_items add column if not exists pack_grams               integer;
alter table public.order_items add column if not exists created_at               timestamptz not null default now();
create index if not exists order_items_order_idx on public.order_items(order_id);

-- Relax NOT NULL on any unknown legacy column without a default, so the RPCs
-- below can always insert rows.
do $$
declare r record;
begin
  for r in select table_name, column_name from information_schema.columns
           where table_schema = 'public' and is_nullable = 'NO' and column_default is null
             and is_identity = 'NO' and is_generated = 'NEVER' and column_name <> 'id'
             and table_name in ('profiles','categories','products','promotions','orders','order_items')
             and (table_name || '.' || column_name) not in
                 ('categories.name','products.name','orders.customer_id','order_items.order_id') loop
    execute format('alter table public.%I alter column %I drop not null', r.table_name, r.column_name);
  end loop;
end $$;

-- Backfill legacy rows
update public.orders set status = 'confirmed' where status = 'preparing';
update public.order_items oi
   set product_name = coalesce(oi.product_name, p.name)
  from public.products p where p.id = oi.product_id and oi.product_name is null;
update public.order_items
   set discounted_unit_price = unit_price
 where discounted_unit_price = 0 and unit_price > 0;
update public.order_items
   set line_total = discounted_unit_price * quantity
 where line_total = 0 and discounted_unit_price > 0;

-- -----------------------------------------------------------------------------
-- 2. Business-rule CHECK constraints (NOT VALID = don't fail on legacy rows)
-- -----------------------------------------------------------------------------
alter table public.profiles add constraint profiles_phone_check
  check (phone is null or phone ~ '^[0-9]{1,11}$') not valid;
alter table public.profiles add constraint profiles_role_check
  check (role in ('customer','inventory_manager','admin','delivery')) not valid;

alter table public.products add constraint products_price_check
  check (price >= 0) not valid;
alter table public.products add constraint products_discount_percent_check
  check (discount_percent >= 0 and discount_percent < 100) not valid;
alter table public.products add constraint products_stock_quantity_check
  check (stock_quantity >= 0) not valid;

alter table public.promotions add constraint promotions_flat_discount_check
  check (flat_discount_percent >= 0 and flat_discount_percent < 100) not valid;
alter table public.promotions add constraint promotions_schedule_check
  check (starts_at is null or ends_at is null or ends_at >= starts_at) not valid;

alter table public.orders add constraint orders_phone_check
  check (phone ~ '^[0-9]{1,11}$') not valid;
alter table public.orders add constraint orders_payment_method_check
  check (payment_method in ('bkash','bank','cod')) not valid;
alter table public.orders add constraint orders_status_check
  check (status in ('pending','confirmed','packed','out_for_delivery','delivered','cancelled')) not valid;

alter table public.order_items add constraint order_items_quantity_check
  check (quantity > 0) not valid;
alter table public.order_items add constraint order_items_pack_grams_check
  check (pack_grams is null or pack_grams > 0) not valid;
alter table public.products add constraint products_unit_type_check
  check (unit_type in ('piece','weight')) not valid;
alter table public.products add constraint products_pack_sizes_check
  check (unit_type = 'piece' or (cardinality(pack_sizes_g) > 0 and 0 < all (pack_sizes_g))) not valid;

-- -----------------------------------------------------------------------------
-- 3. Role helpers
-- -----------------------------------------------------------------------------
create or replace function public.current_app_role()
-- PL/pgSQL with an explicit text cast: the SQL-language version failed inside
-- storage policies with 42P13 (see storage_upload_fix.sql).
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

-- Delivery people (see section 17): deliver orders, confirm them with the code.
create or replace function public.is_delivery()
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return public.current_app_role() = 'delivery';
end;
$$;

-- True while inside one of the trusted RPCs below (transaction-local flag).
create or replace function public._in_rpc()
returns boolean language sql stable as $$
  select coalesce(current_setting('daily_basket.rpc', true), '') = 'on';
$$;

-- -----------------------------------------------------------------------------
-- 4. Profiles: auto-create on sign-up, protect the role column
-- -----------------------------------------------------------------------------
-- A failed profile insert never blocks sign-up (see fix_signup.sql).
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

-- Backfill profiles for users that signed up before this trigger existed
insert into public.profiles (id, full_name, role)
select u.id, nullif(trim(u.raw_user_meta_data->>'full_name'), ''), 'customer'
  from auth.users u
on conflict (id) do nothing;

create or replace function public.trg_protect_profile_role_fn()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- auth.uid() is null in the SQL editor / service role: allowed (used to promote staff)
  if new.role is distinct from old.role and auth.uid() is not null and not public.is_admin() then
    raise exception 'Only an admin can change user roles' using errcode = '42501';
  end if;
  return new;
end $$;

create trigger trg_protect_profile_role
  before update on public.profiles
  for each row execute function public.trg_protect_profile_role_fn();

-- -----------------------------------------------------------------------------
-- 5. Products: only admins may set product discounts
-- -----------------------------------------------------------------------------
create or replace function public.trg_guard_product_changes_fn()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() and not public._in_rpc() then
    if (tg_op = 'INSERT' and coalesce(new.discount_percent, 0) <> 0)
       or (tg_op = 'UPDATE' and new.discount_percent is distinct from old.discount_percent) then
      raise exception 'Only an admin can set product discounts' using errcode = '42501';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger trg_guard_product_changes
  before insert or update on public.products
  for each row execute function public.trg_guard_product_changes_fn();

-- -----------------------------------------------------------------------------
-- 6. Pricing helpers
-- -----------------------------------------------------------------------------
create or replace function public.get_active_flat_discount()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(max(flat_discount_percent), 0)
    from public.promotions
   where is_active
     and flat_discount_percent > 0
     and (starts_at is null or starts_at <= now())
     and (ends_at   is null or ends_at   >= now());
$$;

-- Recompute an order's bill from its items.
-- Delivery: 80 BDT when the discounted amount is <= 1,999 BDT, free when > 1,999.
create or replace function public.recalc_order_totals(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_gross numeric(12,2);
  v_sub   numeric(12,2);
  v_pct   numeric(5,2);
  v_flat  numeric(12,2);
  v_net   numeric(12,2);
  v_fee   numeric(12,2);
begin
  select coalesce(sum(unit_price * quantity), 0), coalesce(sum(line_total), 0)
    into v_gross, v_sub
    from public.order_items where order_id = p_order_id;

  select flat_discount_percent into v_pct from public.orders where id = p_order_id;
  v_flat := round(v_sub * coalesce(v_pct, 0) / 100, 2);
  v_net  := v_sub - v_flat;
  v_fee  := case when v_net > 1999 then 0 else 80 end;

  perform set_config('daily_basket.rpc', 'on', true);
  update public.orders
     set items_total            = v_gross,
         product_discount_total = v_gross - v_sub,
         subtotal               = v_sub,
         flat_discount_amount   = v_flat,
         delivery_fee           = v_fee,
         total_amount           = v_net + v_fee
   where id = p_order_id;
end $$;

-- Locks products, validates stock, deducts inventory and inserts item snapshots.
-- "250 gm", "1 kg", "1.5 kg"
create or replace function public.pack_label(p_grams integer)
returns text language sql immutable as $$
  select case
    when p_grams < 1000 then p_grams || ' gm'
    else rtrim(rtrim(to_char(p_grams / 1000.0, 'FM999990.000'), '0'), '.') || ' kg'
  end;
$$;
grant execute on function public.pack_label(integer) to anon, authenticated;

-- Locks products, validates stock (grams for weight products), deducts
-- inventory and inserts item snapshots (one line per product + pack size).
create or replace function public._add_order_lines(p_order_id uuid, p_items jsonb, p_after_confirmation boolean)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_item record;
  v_prod public.products%rowtype;
  v_pack integer;
  v_need integer;
  v_unit numeric(10,2);
  v_disc numeric(10,2);
  v_name text;
  v_occasion numeric(5,2);
  v_pct  numeric(5,2);
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Your basket is empty';
  end if;

  perform set_config('daily_basket.rpc', 'on', true);

  -- During an occasional discount products sell at their regular price
  -- and only the occasion discount applies (no stacking).
  select coalesce(flat_discount_percent, 0) into v_occasion
    from public.orders where id = p_order_id;

  -- One line per product + pack size; lock rows in a stable order.
  for v_item in
    select (e->>'product_id')::uuid                 as product_id,
           nullif(e->>'pack_grams', '')::integer    as pack_grams,
           sum((e->>'quantity')::int)               as qty
      from jsonb_array_elements(p_items) e
     group by 1, 2
     order by 1, 2
  loop
    if v_item.product_id is null then
      raise exception 'Invalid product in basket';
    end if;
    if v_item.qty is null or v_item.qty <= 0 then
      raise exception 'Quantity must be at least 1';
    end if;

    select * into v_prod from public.products where id = v_item.product_id for update;
    if not found then
      raise exception 'A product in your basket no longer exists';
    end if;

    if v_prod.unit_type = 'weight' then
      v_pack := v_item.pack_grams;
      if v_pack is null or not (v_pack = any (v_prod.pack_sizes_g)) then
        raise exception 'Please choose a pack size for %', v_prod.name;
      end if;
      v_need := v_pack * v_item.qty;                         -- grams
      v_unit := round(v_prod.price * v_pack / 1000.0, 2);    -- price per pack
      v_name := v_prod.name || ' (' || public.pack_label(v_pack) || ')';
    else
      v_pack := null;
      v_need := v_item.qty;
      v_unit := v_prod.price;
      v_name := v_prod.name;
    end if;

    if not v_prod.is_available or v_prod.stock_quantity <= 0 then
      raise exception '% is out of stock', v_prod.name;
    end if;
    if v_prod.stock_quantity < v_need then
      if v_prod.unit_type = 'weight' then
        raise exception 'Only % left of %', public.pack_label(v_prod.stock_quantity), v_prod.name;
      else
        raise exception 'Only % left in stock for %', v_prod.stock_quantity, v_prod.name;
      end if;
    end if;

    update public.products
       set stock_quantity = stock_quantity - v_need
     where id = v_prod.id;

    v_pct  := case when coalesce(v_occasion, 0) > 0 then 0
                   else coalesce(v_prod.discount_percent, 0) end;
    v_disc := round(v_unit * (1 - v_pct / 100), 2);

    insert into public.order_items
      (order_id, product_id, product_name, unit_price, discount_percent,
       discounted_unit_price, quantity, line_total, added_after_confirmation, pack_grams)
    values
      (p_order_id, v_prod.id, v_name, v_unit, v_pct,
       v_disc, v_item.qty, v_disc * v_item.qty, p_after_confirmation, v_pack);
  end loop;
end $$;

-- -----------------------------------------------------------------------------
-- 7. Customer RPCs
-- -----------------------------------------------------------------------------
create or replace function public.place_order(
  p_items            jsonb,
  p_delivery_address text,
  p_phone            text,
  p_payment_method   text default 'cod',
  p_customer_name    text default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid   uuid := auth.uid();
  v_phone text := trim(coalesce(p_phone, ''));
  v_addr  text := trim(coalesce(p_delivery_address, ''));
  v_pm    text := lower(trim(coalesce(p_payment_method, 'cod')));
  v_name  text;
  v_id    uuid;
  v_order public.orders%rowtype;
begin
  if v_uid is null then
    raise exception 'Please sign in to place an order' using errcode = '28000';
  end if;
  if v_phone !~ '^[0-9]{1,11}$' then
    raise exception 'Phone number must contain digits only (maximum 11 digits)';
  end if;
  if v_addr = '' then
    raise exception 'Delivery address is required';
  end if;
  if v_pm not in ('bkash','bank','cod') then
    raise exception 'Payment method must be bKash, Bank or Cash on Delivery';
  end if;

  perform set_config('daily_basket.rpc', 'on', true);

  select coalesce(nullif(trim(p_customer_name), ''), full_name)
    into v_name from public.profiles where id = v_uid;
  v_name := coalesce(v_name, nullif(trim(p_customer_name), ''));

  insert into public.orders
    (customer_id, customer_name, phone, delivery_address, payment_method, status, flat_discount_percent)
  values
    (v_uid, v_name, v_phone, v_addr, v_pm, 'pending', public.get_active_flat_discount())
  returning id into v_id;

  perform public._add_order_lines(v_id, p_items, false);
  perform public.recalc_order_totals(v_id);

  -- Remember delivery details for next time
  update public.profiles
     set phone   = coalesce(phone, v_phone),
         address = coalesce(address, v_addr)
   where id = v_uid;

  select * into v_order from public.orders where id = v_id;
  return to_jsonb(v_order);
end $$;

create or replace function public.add_items_to_order(p_order_id uuid, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please sign in first' using errcode = '28000';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found or v_order.customer_id <> auth.uid() then
    raise exception 'Order not found';
  end if;
  if v_order.status in ('packed','out_for_delivery','delivered') then
    raise exception 'This order has already been packed — no more products can be added';
  end if;
  if v_order.status <> 'pending' and v_order.status <> 'confirmed' then
    raise exception 'Products cannot be added to a % order', v_order.status;
  end if;

  perform public._add_order_lines(p_order_id, p_items, v_order.status = 'confirmed');
  perform public.recalc_order_totals(p_order_id);

  select * into v_order from public.orders where id = p_order_id;
  return to_jsonb(v_order);
end $$;

-- Convenience wrapper; the lifecycle trigger does the real enforcement.
create or replace function public.cancel_order(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
begin
  select * into v_order from public.orders where id = p_order_id for update;
  if not found or (v_order.customer_id <> auth.uid() and not public.is_staff()) then
    raise exception 'Order not found';
  end if;
  update public.orders set status = 'cancelled' where id = p_order_id;
  select * into v_order from public.orders where id = p_order_id;
  return to_jsonb(v_order);
end $$;

-- -----------------------------------------------------------------------------
-- 8. Order lifecycle triggers
-- -----------------------------------------------------------------------------
create or replace function public.trg_enforce_order_lifecycle_fn()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_uid   uuid := auth.uid();
  v_staff boolean := public.is_staff();
  v_meta  text[] := array['status','updated_at','confirmed_at','packed_at',
                          'out_for_delivery_at','delivered_at','cancelled_at','cancelled_by'];
begin
  -- Outside trusted RPCs, signed-in users may only change the status.
  if v_uid is not null and not public._in_rpc()
     and (to_jsonb(new) - v_meta) is distinct from (to_jsonb(old) - v_meta) then
    raise exception 'Order details can only be changed by adding products before packing'
      using errcode = '42501';
  end if;

  if new.status is distinct from old.status then
    if old.status in ('cancelled','delivered') then
      raise exception 'This order is already %', old.status;
    end if;

    if v_uid is not null and not v_staff and not public._in_rpc() then
      -- Customer
      if old.customer_id <> v_uid then
        raise exception 'Order not found' using errcode = '42501';
      end if;
      if new.status <> 'cancelled' then
        raise exception 'Customers can only cancel orders' using errcode = '42501';
      end if;
      if old.status <> 'pending' then
        raise exception 'This order was confirmed by the store and can no longer be cancelled'
          using errcode = '42501';
      end if;
      if old.created_at <= now() - interval '2 minutes' then
        raise exception 'This order was confirmed automatically after 2 minutes and can no longer be cancelled'
          using errcode = '42501';
      end if;
    elsif v_uid is not null and not public._in_rpc() then
      -- Inventory manager / admin: forward-only. "Delivered" needs the
      -- customer's delivery code (confirm_delivery, section 17).
      if old.status = 'out_for_delivery' and new.status = 'delivered' then
        raise exception 'Enter the customer''s delivery code to mark this order delivered'
          using errcode = '42501';
      end if;
      if not ((old.status, new.status) in (
                ('pending','confirmed'), ('confirmed','packed'),
                ('packed','out_for_delivery'),
                ('pending','cancelled'), ('confirmed','cancelled'))) then
        raise exception 'Cannot move an order from % to %', old.status, new.status;
      end if;
    end if;

    case new.status
      when 'confirmed'        then new.confirmed_at        := coalesce(new.confirmed_at, now());
      when 'packed'           then new.packed_at           := coalesce(new.packed_at, now());
      when 'out_for_delivery' then new.out_for_delivery_at := coalesce(new.out_for_delivery_at, now());
      when 'delivered'        then new.delivered_at        := coalesce(new.delivered_at, now());
      when 'cancelled'        then new.cancelled_at := now(); new.cancelled_by := v_uid;
      else null;
    end case;
  end if;

  new.updated_at := now();
  return new;
end $$;

create trigger trg_enforce_order_lifecycle
  before update on public.orders
  for each row execute function public.trg_enforce_order_lifecycle_fn();

-- Customer cancellation → put every cancelled item's quantity back in stock.
create or replace function public.trg_restore_stock_on_order_cancel_fn()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform set_config('daily_basket.rpc', 'on', true);
  update public.products p
     set stock_quantity = p.stock_quantity + x.qty
    from (select product_id, sum(quantity * coalesce(pack_grams, 1)) as qty
            from public.order_items
           where order_id = new.id and product_id is not null
           group by product_id) x
   where p.id = x.product_id;
  perform set_config('daily_basket.rpc', 'off', true);
  return new;
end $$;

create trigger trg_restore_stock_on_order_cancel
  after update of status on public.orders
  for each row
  when (new.status = 'cancelled' and old.status is distinct from 'cancelled')
  execute function public.trg_restore_stock_on_order_cancel_fn();

-- Items may only be added (through the RPC) while pending/confirmed — never once packed.
create or replace function public.trg_guard_order_items_insert_fn()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_status text;
begin
  select status into v_status from public.orders where id = new.order_id;
  if v_status is null then
    raise exception 'Order not found';
  end if;
  if v_status not in ('pending','confirmed') then
    raise exception 'Order is % — no more products can be added', v_status;
  end if;
  if auth.uid() is not null and not public._in_rpc() then
    raise exception 'Use add_items_to_order to add products' using errcode = '42501';
  end if;
  return new;
end $$;

create trigger trg_guard_order_items_insert
  before insert on public.order_items
  for each row execute function public.trg_guard_order_items_insert_fn();

-- -----------------------------------------------------------------------------
-- 9. Admin analytics
-- -----------------------------------------------------------------------------
-- Revenue = total_amount of orders the store has accepted
-- (confirmed, packed, out_for_delivery, delivered), bucketed by Dhaka-time week (Mon–Sun).
create or replace function public.get_weekly_revenue_comparison(p_weeks int default 8)
returns table (
  week_start       date,
  week_end         date,
  order_count      bigint,
  revenue          numeric,
  previous_revenue numeric,
  change_amount    numeric,
  change_percent   numeric
) language plpgsql stable security definer set search_path = public as $$
declare
  v_weeks int := least(greatest(coalesce(p_weeks, 8), 1), 104);
  v_this  date := date_trunc('week', now() at time zone 'Asia/Dhaka')::date;
begin
  if not public.is_admin() then
    raise exception 'Only admins can view revenue analytics' using errcode = '42501';
  end if;

  return query
  with weeks as (
    select (v_this - (g * 7))::date as ws
      from generate_series(0, v_weeks) g          -- one extra week for the first delta
  ), agg as (
    select date_trunc('week', o.created_at at time zone 'Asia/Dhaka')::date as ws,
           count(*) as c, sum(o.total_amount) as rev
      from public.orders o
     where o.status in ('confirmed','packed','out_for_delivery','delivered')
       and o.created_at >= ((v_this - v_weeks * 7)::timestamp at time zone 'Asia/Dhaka')
     group by 1
  ), series as (
    select w.ws, coalesce(a.c, 0)::bigint as c, coalesce(a.rev, 0)::numeric as rev,
           lag(coalesce(a.rev, 0)::numeric) over (order by w.ws) as prev
      from weeks w left join agg a on a.ws = w.ws
  )
  select s.ws, (s.ws + 6)::date, s.c, s.rev, s.prev,
         s.rev - s.prev,
         case when s.prev > 0 then round((s.rev - s.prev) / s.prev * 100, 2) end
    from series s
   where s.ws > v_this - v_weeks * 7
   order by s.ws;
end $$;

-- -----------------------------------------------------------------------------
-- 9b. Auto-confirm orders the store hasn't confirmed within 2 minutes
-- -----------------------------------------------------------------------------
-- Confirm every order that has been pending for 2 minutes or more.
--    Only ever moves pending → confirmed, so anyone signed in may call it
--    (the app calls it when orders are opened, as a backup for the schedule).
create or replace function public.auto_confirm_pending_orders()
returns integer language plpgsql security definer set search_path = public as $$
declare
  v_count integer;
begin
  perform set_config('daily_basket.rpc', 'on', true);
  update public.orders
     set status = 'confirmed'
   where status = 'pending'
     and created_at <= now() - interval '2 minutes';
  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function public.auto_confirm_pending_orders() from public, anon;
grant execute on function public.auto_confirm_pending_orders() to authenticated;

-- Run it every 15 seconds with pg_cron (every minute on older pg_cron).
--    If pg_cron can't be enabled here, the app's backup call still works;
--    you can also enable it under Database → Extensions → pg_cron.
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron is not available (%). Orders will auto-confirm when the app opens orders.', sqlerrm;
    return;
  end;
  begin
    perform cron.schedule('daily-basket-auto-confirm', '15 seconds',
                          'select public.auto_confirm_pending_orders()');
  exception when others then
    perform cron.schedule('daily-basket-auto-confirm', '* * * * *',
                          'select public.auto_confirm_pending_orders()');
  end;
end $$;

-- -----------------------------------------------------------------------------
-- 10. Function privileges
-- -----------------------------------------------------------------------------
revoke all on function public._add_order_lines(uuid, jsonb, boolean) from public, anon, authenticated;
revoke all on function public.recalc_order_totals(uuid) from public, anon, authenticated;
revoke all on function public.place_order(jsonb, text, text, text, text) from public, anon;
revoke all on function public.add_items_to_order(uuid, jsonb) from public, anon;
revoke all on function public.cancel_order(uuid) from public, anon;
revoke all on function public.get_weekly_revenue_comparison(int) from public, anon;
grant execute on function public.place_order(jsonb, text, text, text, text) to authenticated;
grant execute on function public.add_items_to_order(uuid, jsonb) to authenticated;
grant execute on function public.cancel_order(uuid) to authenticated;
grant execute on function public.get_weekly_revenue_comparison(int) to authenticated;
grant execute on function public.get_active_flat_discount() to anon, authenticated;
grant execute on function public.current_app_role() to anon, authenticated;
grant execute on function public.is_staff() to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.is_delivery() to anon, authenticated;

-- -----------------------------------------------------------------------------
-- 11. Row-Level Security
-- -----------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant select on public.categories, public.products, public.promotions to anon;
grant select, insert, update, delete on
  public.profiles, public.categories, public.products, public.promotions,
  public.orders, public.order_items to authenticated;

alter table public.profiles    enable row level security;
alter table public.categories  enable row level security;
alter table public.products    enable row level security;
alter table public.promotions  enable row level security;
alter table public.orders      enable row level security;
alter table public.order_items enable row level security;

-- profiles
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_staff());
create policy profiles_insert on public.profiles for insert to authenticated
  with check (id = auth.uid());
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

-- catalogue: everyone can browse (guests too), staff manage
create policy categories_select on public.categories for select to anon, authenticated using (true);
create policy categories_write  on public.categories for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy products_select on public.products for select to anon, authenticated using (true);
create policy products_write  on public.products for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- occasional flat discounts: admin only
create policy promotions_select on public.promotions for select to anon, authenticated using (true);
create policy promotions_write  on public.promotions for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- orders: created only via place_order(); customers see/cancel their own; staff see all
create policy orders_select on public.orders for select to authenticated
  using (customer_id = auth.uid() or public.is_staff());
create policy orders_update on public.orders for update to authenticated
  using ((customer_id = auth.uid() and status = 'pending') or public.is_staff())
  with check (customer_id = auth.uid() or public.is_staff());

-- order_items: read-only for clients (inserted by RPCs)
create policy order_items_select on public.order_items for select to authenticated
  using (exists (select 1 from public.orders o
                  where o.id = order_items.order_id
                    and (o.customer_id = auth.uid() or public.is_staff())));

-- delivery people: orders out for delivery (and those delivered in the last day)
create policy orders_select_delivery on public.orders for select to authenticated
  using (public.is_delivery()
         and (status = 'out_for_delivery'
              or (status = 'delivered' and delivered_at > now() - interval '24 hours')));
create policy order_items_select_delivery on public.order_items for select to authenticated
  using (public.is_delivery()
         and exists (select 1 from public.orders o
                      where o.id = order_items.order_id
                        and (o.status = 'out_for_delivery'
                             or (o.status = 'delivered'
                                 and o.delivered_at > now() - interval '24 hours'))));

-- -----------------------------------------------------------------------------
-- 12. Storage bucket for product images
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do update set public = true;

drop policy if exists "daily_basket_images_read"   on storage.objects;
drop policy if exists "daily_basket_images_insert" on storage.objects;
drop policy if exists "daily_basket_images_update" on storage.objects;
drop policy if exists "daily_basket_images_delete" on storage.objects;
drop policy if exists "product_images_staff_upload" on storage.objects; -- old, broke uploads

create policy "daily_basket_images_read" on storage.objects for select
  using (bucket_id = 'product-images');
create policy "daily_basket_images_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and public.is_staff());
create policy "daily_basket_images_update" on storage.objects for update to authenticated
  using (bucket_id = 'product-images' and public.is_staff())
  with check (bucket_id = 'product-images' and public.is_staff());
create policy "daily_basket_images_delete" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and public.is_staff());

-- -----------------------------------------------------------------------------
-- 13. Realtime (live stock and order status)
-- -----------------------------------------------------------------------------
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['products','orders','order_items','promotions'] loop
      if not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 14. Demo catalogue (only if the store is empty)
-- -----------------------------------------------------------------------------
do $$
declare
  c_veg uuid; c_fruit uuid; c_dairy uuid; c_grocery uuid;
begin
  if exists (select 1 from public.products) then
    return;
  end if;
  insert into public.categories (name) values ('Vegetables') returning id into c_veg;
  insert into public.categories (name) values ('Fruits')     returning id into c_fruit;
  insert into public.categories (name) values ('Dairy & Eggs') returning id into c_dairy;
  insert into public.categories (name) values ('Rice, Dal & Oil') returning id into c_grocery;

  insert into public.products (name, description, category_id, price, discount_percent, stock_quantity) values
    ('Potato (1 kg)',        'Fresh local potatoes',          c_veg,     45,   0, 200),
    ('Onion (1 kg)',         'Deshi onion',                   c_veg,     90,   5, 150),
    ('Tomato (500 g)',       'Ripe red tomatoes',             c_veg,     60,   0,  80),
    ('Banana (12 pcs)',      'Sagor kola',                    c_fruit,  120,  10,  60),
    ('Mango (1 kg)',         'Himsagar mango',                c_fruit,  220,   0,  40),
    ('Fresh Milk (1 L)',     'Pasteurised liquid milk',       c_dairy,   95,   0, 100),
    ('Farm Eggs (12 pcs)',   'Brown farm eggs',               c_dairy,  165,   0,  70),
    ('Miniket Rice (5 kg)',  'Premium miniket rice',          c_grocery, 420,  8,  50),
    ('Masoor Dal (1 kg)',    'Red lentils',                   c_grocery, 140,  0,  90),
    ('Soybean Oil (5 L)',    'Fortified soybean oil',         c_grocery, 890,  5,  30);
end $$;

-- -----------------------------------------------------------------------------
-- Make staff accounts (run separately, replacing the email):
--   update public.profiles set role = 'admin'
--    where id = (select id from auth.users where email = 'admin@example.com');
--   update public.profiles set role = 'inventory_manager'
--    where id = (select id from auth.users where email = 'manager@example.com');
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 15. Category tree, per-kg products and demo items (see categories_and_units.sql)
-- -----------------------------------------------------------------------------
create or replace function pg_temp.db_cat(p_name text, p_parent uuid, p_sort int)
returns uuid language plpgsql as $$
declare v uuid;
begin
  select id into v from public.categories
   where lower(name) = lower(p_name) and parent_id is not distinct from p_parent
   limit 1;
  if v is null then
    insert into public.categories (name, parent_id, sort_order)
    values (p_name, p_parent, p_sort) returning id into v;
  else
    update public.categories set sort_order = p_sort where id = v;
  end if;
  return v;
end $$;

create or replace function pg_temp.db_product(
  p_name text, p_cat uuid, p_price numeric, p_disc numeric, p_stock int,
  p_unit text, p_packs int[], p_desc text)
returns void language plpgsql as $$
begin
  if not exists (select 1 from public.products where lower(name) = lower(p_name)) then
    insert into public.products
      (name, description, category_id, price, discount_percent, stock_quantity, unit_type, pack_sizes_g)
    values (p_name, p_desc, p_cat, p_price, p_disc, p_stock, p_unit, coalesce(p_packs, '{}'));
  end if;
end $$;

do $$
declare
  c_food uuid; c_baby uuid; c_clean uuid; c_kitchen uuid;
  c_fv uuid; c_fresh_fruit uuid; c_fresh_veg uuid; c_dry_fruit uuid; c_dry_veg uuid;
  c_meat uuid; c_eggs uuid; c_drinks uuid; c_snacks uuid; c_dairy uuid; c_breakfast uuid; c_cooking uuid;
  c_baby_wipes uuid; c_baby_bath uuid; c_dish uuid; c_laundry uuid; c_toilet uuid; c_air uuid;
  c_kitchen_acc uuid; c_electrical uuid;
  v_old uuid;
begin
  -- Top level
  c_food    := pg_temp.db_cat('Food', null, 1);
  c_baby    := pg_temp.db_cat('Baby Food & Care', null, 2);
  c_clean   := pg_temp.db_cat('Home Cleaning', null, 3);
  c_kitchen := pg_temp.db_cat('Home & Kitchen', null, 4);

  -- Food
  c_fv        := pg_temp.db_cat('Fruits & Vegetables', c_food, 1);
  c_fresh_fruit := pg_temp.db_cat('Fresh Fruits', c_fv, 1);
  c_fresh_veg := pg_temp.db_cat('Fresh Vegetables', c_fv, 2);
  c_dry_fruit := pg_temp.db_cat('Dry Fruits', c_fv, 3);
  c_dry_veg   := pg_temp.db_cat('Dry Vegetables', c_fv, 4);
  c_meat      := pg_temp.db_cat('Meat & Fish', c_food, 2);
  c_eggs      := pg_temp.db_cat('Eggs', c_food, 3);
  perform pg_temp.db_cat('Baking Needs', c_food, 4);
  c_drinks    := pg_temp.db_cat('Drinks', c_food, 5);
  c_snacks    := pg_temp.db_cat('Snacks', c_food, 6);
  perform pg_temp.db_cat('Frozen', c_food, 7);
  perform pg_temp.db_cat('Canned Food', c_food, 8);
  perform pg_temp.db_cat('Ice Cream', c_food, 9);
  perform pg_temp.db_cat('Candy & Chocolate', c_food, 10);
  c_dairy     := pg_temp.db_cat('Dairy', c_food, 11);
  c_breakfast := pg_temp.db_cat('Breakfast', c_food, 12);
  perform pg_temp.db_cat('Sauces & Pickles', c_food, 13);
  c_cooking   := pg_temp.db_cat('Cooking', c_food, 14);

  -- Baby Food & Care
  perform pg_temp.db_cat('Baby Food', c_baby, 1);
  c_baby_wipes := pg_temp.db_cat('Baby Wipes', c_baby, 2);
  c_baby_bath  := pg_temp.db_cat('Baby Bath & Skincare', c_baby, 3);
  perform pg_temp.db_cat('Baby Oral Care', c_baby, 4);
  perform pg_temp.db_cat('Baby Accessories', c_baby, 5);

  -- Home Cleaning
  c_dish    := pg_temp.db_cat('Dish Cleaner', c_clean, 1);
  c_laundry := pg_temp.db_cat('Laundry', c_clean, 2);
  c_air     := pg_temp.db_cat('Air Fresheners', c_clean, 3);
  perform pg_temp.db_cat('Floor Glass & Wood Cleaners', c_clean, 4);
  c_toilet  := pg_temp.db_cat('Toilet Cleaners', c_clean, 5);
  perform pg_temp.db_cat('Pest Control', c_clean, 6);
  perform pg_temp.db_cat('Trash Supplies', c_clean, 7);

  -- Home & Kitchen
  perform pg_temp.db_cat('Home Appliance', c_kitchen, 1);
  c_kitchen_acc := pg_temp.db_cat('Kitchen Accessories', c_kitchen, 2);
  perform pg_temp.db_cat('Kitchen Essentials', c_kitchen, 3);
  perform pg_temp.db_cat('Home Accessories', c_kitchen, 4);
  c_electrical := pg_temp.db_cat('Electrical & Power Solutions', c_kitchen, 5);
  perform pg_temp.db_cat('Tools & Hardware', c_kitchen, 6);

  -- Move the original flat demo categories into the tree, then remove them.
  select id into v_old from public.categories where name = 'Vegetables' and parent_id is null;
  if v_old is not null then
    update public.products set category_id = c_fresh_veg where category_id = v_old;
  end if;
  select id into v_old from public.categories where name = 'Fruits' and parent_id is null;
  if v_old is not null then
    update public.products set category_id = c_fresh_fruit where category_id = v_old;
  end if;
  select id into v_old from public.categories where name = 'Dairy & Eggs' and parent_id is null;
  if v_old is not null then
    update public.products set category_id = c_eggs  where category_id = v_old and name ilike '%egg%';
    update public.products set category_id = c_dairy where category_id = v_old;
  end if;
  select id into v_old from public.categories where name = 'Rice, Dal & Oil' and parent_id is null;
  if v_old is not null then
    update public.products set category_id = c_cooking where category_id = v_old;
  end if;
  delete from public.categories c
   where c.parent_id is null
     and c.name in ('Vegetables', 'Fruits', 'Dairy & Eggs', 'Rice, Dal & Oil')
     and not exists (select 1 from public.products p where p.category_id = c.id)
     and not exists (select 1 from public.categories k where k.parent_id = c.id);

  -- Original demo produce becomes per-kg (stock converted to grams; past
  -- order lines get their pack size so cancellations restore correctly).
  update public.order_items oi set pack_grams = 1000
    from public.products p
   where oi.product_id = p.id and oi.pack_grams is null and p.unit_type = 'piece'
     and p.name in ('Potato (1 kg)', 'Onion (1 kg)', 'Mango (1 kg)');
  update public.order_items oi set pack_grams = 500
    from public.products p
   where oi.product_id = p.id and oi.pack_grams is null and p.unit_type = 'piece'
     and p.name = 'Tomato (500 g)';
  update public.products set name = 'Potato (Alu)', unit_type = 'weight', price = 45,
         pack_sizes_g = '{500,1000}', stock_quantity = stock_quantity * 1000
   where name = 'Potato (1 kg)' and unit_type = 'piece';
  update public.products set name = 'Onion (Deshi)', unit_type = 'weight', price = 90,
         pack_sizes_g = '{250,500,1000}', stock_quantity = stock_quantity * 1000
   where name = 'Onion (1 kg)' and unit_type = 'piece';
  update public.products set name = 'Tomato', unit_type = 'weight', price = 120,
         pack_sizes_g = '{250,500,1000}', stock_quantity = stock_quantity * 500
   where name = 'Tomato (500 g)' and unit_type = 'piece';
  update public.products set name = 'Mango (Himsagar)', unit_type = 'weight', price = 220,
         pack_sizes_g = '{500,1000}', stock_quantity = stock_quantity * 1000
   where name = 'Mango (1 kg)' and unit_type = 'piece';

  -- A few demo products so the new categories aren't empty
  -- (weight products: price per kg, stock in grams).
  perform pg_temp.db_product('Kacha Morich (Green Chilli)', c_fresh_veg, 100, 0, 20000, 'weight', '{100,250,500,1000}', 'Fresh green chillies');
  perform pg_temp.db_product('Shosha (Cucumber)', c_fresh_veg, 60, 0, 40000, 'weight', '{500,1000}', 'Crisp local cucumber');
  perform pg_temp.db_product('Capsicum (Green)', c_fresh_veg, 280, 0, 10000, 'weight', '{100,250,500,1000}', 'Green bell pepper');
  perform pg_temp.db_product('Mishti Kumra (Sweet Pumpkin)', c_fresh_veg, 45, 0, 50000, 'weight', '{500,1000}', 'Sweet pumpkin, cut to order');
  perform pg_temp.db_product('Fulcopy (Cauliflower)', c_fresh_veg, 45, 35, 60, 'piece', null, 'Per piece');
  perform pg_temp.db_product('Badhakopi (Cabbage)', c_fresh_veg, 40, 27.5, 60, 'piece', null, 'Per piece');
  perform pg_temp.db_product('Apple (Fuji)', c_fresh_fruit, 320, 5, 30000, 'weight', '{250,500,1000}', 'Imported Fuji apples');
  perform pg_temp.db_product('Malta (Orange)', c_fresh_fruit, 240, 0, 30000, 'weight', '{500,1000}', 'Juicy malta');
  perform pg_temp.db_product('Dab (Green Coconut)', c_fresh_fruit, 120, 0, 40, 'piece', null, 'Per piece');
  perform pg_temp.db_product('Cashew Nut', c_dry_fruit, 1600, 0, 5000, 'weight', '{100,250,500}', 'Premium cashews');
  perform pg_temp.db_product('Raisins (Kismis)', c_dry_fruit, 900, 0, 5000, 'weight', '{100,250}', 'Golden raisins');
  perform pg_temp.db_product('Dry Red Chilli', c_dry_veg, 450, 0, 8000, 'weight', '{100,250,500}', 'Sun-dried red chilli');
  perform pg_temp.db_product('Broiler Chicken (Skinless)', c_meat, 380, 0, 40000, 'weight', '{500,1000}', 'Cleaned and cut');
  perform pg_temp.db_product('Rui Fish', c_meat, 420, 0, 30000, 'weight', '{1000}', 'Whole fish, cleaned on request');
  perform pg_temp.db_product('Beef (Bone-in)', c_meat, 780, 0, 25000, 'weight', '{500,1000}', 'Fresh beef with bone');
  perform pg_temp.db_product('Duck Eggs (12 pcs)', c_eggs, 220, 0, 40, 'piece', null, 'Farm duck eggs');
  perform pg_temp.db_product('Butter (200 g)', c_dairy, 330, 0, 30, 'piece', null, 'Salted butter');
  perform pg_temp.db_product('Chinigura Rice', c_cooking, 160, 0, 100000, 'weight', '{1000}', 'Aromatic rice');
  perform pg_temp.db_product('Salt (1 kg)', c_cooking, 42, 0, 100, 'piece', null, 'Iodised salt');
  perform pg_temp.db_product('Mojo (1 L)', c_drinks, 60, 0, 80, 'piece', null, 'Soft drink');
  perform pg_temp.db_product('Mineral Water (1.5 L)', c_drinks, 30, 0, 120, 'piece', null, 'Drinking water');
  perform pg_temp.db_product('Potato Chips (55 g)', c_snacks, 50, 0, 100, 'piece', null, 'Salted chips');
  perform pg_temp.db_product('Cornflakes (500 g)', c_breakfast, 450, 10, 30, 'piece', null, 'Breakfast cereal');
  perform pg_temp.db_product('Baby Wipes (80 pcs)', c_baby_wipes, 260, 0, 50, 'piece', null, 'Gentle, alcohol-free');
  perform pg_temp.db_product('Baby Lotion (200 ml)', c_baby_bath, 450, 5, 30, 'piece', null, 'Mild baby lotion');
  perform pg_temp.db_product('Dishwashing Liquid (500 ml)', c_dish, 125, 0, 60, 'piece', null, 'Lemon dishwashing liquid');
  perform pg_temp.db_product('Detergent Powder (1 kg)', c_laundry, 210, 5, 60, 'piece', null, 'Washing powder');
  perform pg_temp.db_product('Air Freshener (300 ml)', c_air, 380, 0, 30, 'piece', null, 'Room spray');
  perform pg_temp.db_product('Toilet Cleaner (750 ml)', c_toilet, 160, 0, 50, 'piece', null, 'Kills 99.9% germs');
  perform pg_temp.db_product('Non-stick Fry Pan (24 cm)', c_kitchen_acc, 1450, 10, 15, 'piece', null, 'Induction friendly');
  perform pg_temp.db_product('LED Bulb (12 W)', c_electrical, 220, 0, 60, 'piece', null, 'Cool daylight');
end $$;

-- -----------------------------------------------------------------------------
-- 16. Online payments (see online_payments.sql and supabase/functions/sslcommerz)
-- -----------------------------------------------------------------------------
create table if not exists public.order_payments (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null references public.orders(id) on delete cascade,
  tran_id     text not null unique,
  amount      numeric(12,2) not null check (amount > 0),
  method      text,                       -- what the customer chose: bkash / bank
  status      text not null default 'initiated'
              check (status in ('initiated','paid','failed','cancelled')),
  val_id      text,                       -- SSLCommerz validation id
  card_type   text,                       -- e.g. "BKASH-BKash", "VISA-Dutch Bangla"
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists order_payments_order_idx on public.order_payments(order_id, created_at desc);

alter table public.order_payments enable row level security;
revoke all on public.order_payments from anon, authenticated;
grant select on public.order_payments to authenticated;

-- The payment server (Edge Function, service_role) reads orders and records
-- payments. RLS doesn't apply to service_role, but table privileges do.
grant usage on schema public to service_role;
grant select, update on public.orders to service_role;
grant select, insert, update on public.order_payments to service_role;
drop policy if exists order_payments_select on public.order_payments;
create policy order_payments_select on public.order_payments for select to authenticated
  using (exists (select 1 from public.orders o
                  where o.id = order_payments.order_id
                    and (o.customer_id = auth.uid() or public.is_staff())));

-- Live payment updates in the app.
do $$
begin
  alter publication supabase_realtime add table public.order_payments;
exception when others then null;
end $$;

-- -----------------------------------------------------------------------------
-- 17. Delivery confirmation code (see delivery_otp.sql for the full story)
-- -----------------------------------------------------------------------------
-- 2. Delivery codes ------------------------------------------------------------
create table if not exists public.order_delivery_codes (
  order_id        uuid primary key references public.orders(id) on delete cascade,
  code            text not null check (code ~ '^[0-9]{4}$'),
  failed_attempts integer not null default 0,
  locked_until    timestamptz,
  verified_at     timestamptz,
  verified_by     uuid references auth.users(id) on delete set null,
  created_at      timestamptz not null default now()
);

alter table public.order_delivery_codes enable row level security;
revoke all on public.order_delivery_codes from anon, authenticated;
grant select on public.order_delivery_codes to authenticated;
grant select on public.order_delivery_codes to service_role;

-- Only the customer who placed the order can read its code.
drop policy if exists order_delivery_codes_select on public.order_delivery_codes;
create policy order_delivery_codes_select on public.order_delivery_codes
  for select to authenticated
  using (exists (select 1 from public.orders o
                  where o.id = order_delivery_codes.order_id
                    and o.customer_id = auth.uid()));

create or replace function public._new_delivery_code()
returns text language sql volatile as $$
  -- gen_random_uuid() uses the strong random source.
  select lpad(((('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))::bit(32)::bigint
                % 10000))::text, 4, '0');
$$;

create or replace function public.trg_create_delivery_code_fn()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'out_for_delivery' and old.status is distinct from 'out_for_delivery' then
    insert into public.order_delivery_codes (order_id, code)
    values (new.id, public._new_delivery_code())
    on conflict (order_id) do update
      set code = excluded.code, failed_attempts = 0, locked_until = null,
          verified_at = null, verified_by = null, created_at = now();
  end if;
  return new;
end $$;

drop trigger if exists trg_create_delivery_code on public.orders;
create trigger trg_create_delivery_code
  after update of status on public.orders
  for each row execute function public.trg_create_delivery_code_fn();

-- Orders already on the way when this file is run get a code too.
insert into public.order_delivery_codes (order_id, code)
select id, public._new_delivery_code()
  from public.orders
 where status = 'out_for_delivery'
on conflict (order_id) do nothing;

-- 3. Confirming a delivery -------------------------------------------------------
-- Returns { ok: true, order } or { ok: false, error, attempts_left }.
-- A wrong code is returned, not raised, so the attempt counter is saved.
create or replace function public.confirm_delivery(p_order_id uuid, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
  v_code  public.order_delivery_codes%rowtype;
  v_tries integer;
begin
  if not (public.is_staff() or public.is_delivery()) then
    raise exception 'Only the store or delivery staff can confirm a delivery'
      using errcode = '42501';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found';
  end if;
  if v_order.status = 'delivered' then
    raise exception 'This order is already delivered';
  end if;
  if v_order.status <> 'out_for_delivery' then
    raise exception 'This order is not out for delivery';
  end if;

  select * into v_code from public.order_delivery_codes
   where order_id = p_order_id for update;
  if not found then
    insert into public.order_delivery_codes (order_id, code)
    values (p_order_id, public._new_delivery_code());
    return jsonb_build_object('ok', false, 'attempts_left', 5, 'error',
      'This order had no delivery code yet. The customer can see a new one in the app now.');
  end if;

  if v_code.locked_until is not null then
    if v_code.locked_until > now() then
      return jsonb_build_object('ok', false, 'attempts_left', 0, 'error',
        format('Too many wrong codes. Try again after %s.',
               to_char(v_code.locked_until at time zone 'Asia/Dhaka', 'HH12:MI AM')));
    end if;
    update public.order_delivery_codes
       set failed_attempts = 0, locked_until = null
     where order_id = p_order_id;
    v_code.failed_attempts := 0;
  end if;

  if coalesce(btrim(p_code), '') <> v_code.code then
    v_tries := v_code.failed_attempts + 1;
    update public.order_delivery_codes
       set failed_attempts = v_tries,
           locked_until = case when v_tries >= 5 then now() + interval '15 minutes' end
     where order_id = p_order_id;
    return jsonb_build_object('ok', false, 'attempts_left', greatest(5 - v_tries, 0),
      'error', case when v_tries >= 5
                    then 'Wrong code 5 times. Locked for 15 minutes.'
                    else 'Wrong code. Ask the customer to check the code in their app.'
               end);
  end if;

  perform set_config('daily_basket.rpc', 'on', true);
  update public.orders set status = 'delivered' where id = p_order_id;
  update public.order_delivery_codes
     set verified_at = now(), verified_by = auth.uid()
   where order_id = p_order_id;

  select * into v_order from public.orders where id = p_order_id;
  return jsonb_build_object('ok', true, 'order', to_jsonb(v_order));
end $$;

revoke all on function public.confirm_delivery(uuid, text) from public, anon;
grant execute on function public.confirm_delivery(uuid, text) to authenticated;
revoke all on function public._new_delivery_code() from public, anon, authenticated;

-- Live updates: customers see their code appear the moment the order is dispatched.
do $$
begin
  alter publication supabase_realtime add table public.order_delivery_codes;
exception when others then null;
end $$;

-- -----------------------------------------------------------------------------
-- 18. Refunds for cancelled orders paid online (see refunds.sql)
-- -----------------------------------------------------------------------------
-- 1. Columns ----------------------------------------------------------------------
alter table public.order_payments add column if not exists bank_tran_id    text;
alter table public.order_payments add column if not exists refund_status   text;
alter table public.order_payments add column if not exists refund_trans_id text;
alter table public.order_payments add column if not exists refund_ref_id   text;
alter table public.order_payments add column if not exists refund_error    text;
alter table public.order_payments add column if not exists refunded_at     timestamptz;
alter table public.order_payments drop constraint if exists order_payments_refund_status_check;
alter table public.order_payments add constraint order_payments_refund_status_check
  check (refund_status is null or refund_status in ('pending','processing','refunded','failed'));

alter table public.orders add column if not exists refund_status   text;
alter table public.orders add column if not exists refunded_amount numeric(12,2) not null default 0;
alter table public.orders add column if not exists refunded_at     timestamptz;
alter table public.orders drop constraint if exists orders_refund_status_check;
alter table public.orders add constraint orders_refund_status_check
  check (refund_status is null or refund_status in ('pending','processing','refunded','failed'));

-- 2. Cancelling a paid order starts a refund ----------------------------------------
-- Runs after trg_enforce_order_lifecycle (triggers fire in name order), so the
-- lifecycle checks have already passed.
create or replace function public.trg_refund_on_cancel_fn()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled'
     and coalesce(new.paid_amount, 0) > 0 and new.refund_status is null then
    new.refund_status := 'pending';
    update public.order_payments
       set refund_status = 'pending', updated_at = now()
     where order_id = new.id and status = 'paid' and refund_status is null;
  end if;
  return new;
end $$;

drop trigger if exists trg_refund_on_cancel on public.orders;
create trigger trg_refund_on_cancel
  before update of status on public.orders
  for each row execute function public.trg_refund_on_cancel_fn();

-- 3. Manual refund (made in the SSLCommerz merchant panel) ---------------------------
create or replace function public.mark_order_refunded(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
begin
  if not public.is_staff() then
    raise exception 'Only the store can record a refund' using errcode = '42501';
  end if;
  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found';
  end if;
  if v_order.status <> 'cancelled' then
    raise exception 'Only cancelled orders are refunded';
  end if;
  if coalesce(v_order.paid_amount, 0) <= 0 then
    raise exception 'Nothing was paid online for this order';
  end if;

  update public.order_payments
     set refund_status = 'refunded', refunded_at = coalesce(refunded_at, now()),
         refund_error = null, updated_at = now()
   where order_id = p_order_id and status = 'paid';

  perform set_config('daily_basket.rpc', 'on', true);
  update public.orders
     set refund_status = 'refunded', refunded_amount = paid_amount,
         refunded_at = coalesce(refunded_at, now())
   where id = p_order_id;

  select * into v_order from public.orders where id = p_order_id;
  return to_jsonb(v_order);
end $$;

revoke all on function public.mark_order_refunded(uuid) from public, anon;
grant execute on function public.mark_order_refunded(uuid) to authenticated;

-- Orders cancelled before this file existed that were paid online.
update public.order_payments p
   set refund_status = 'pending'
  from public.orders o
 where o.id = p.order_id and o.status = 'cancelled'
   and p.status = 'paid' and p.refund_status is null;
do $$
begin
  perform set_config('daily_basket.rpc', 'on', true);
  update public.orders
     set refund_status = 'pending'
   where status = 'cancelled' and paid_amount > 0 and refund_status is null;
end $$;
