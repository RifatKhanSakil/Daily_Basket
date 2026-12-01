-- =============================================================================
-- Daily Basket Monthly — monthly ration subscriptions.
-- Run once in Supabase → SQL Editor. Safe to run again (also upgrades an
-- earlier version of this file). Then redeploy the "sslcommerz" Edge Function
-- (it also takes ration payments and refunds).
--
-- Flow (like a real ration card)
--   1. Customer applies for a ration card (apply_ration): the server prices
--      it, so the total can't be tampered with.        status = pending_review
--   2. Admin reviews the application and confirms it (confirm_ration), or
--      rejects it (reject_ration, nothing was paid).    status = awaiting_payment
--      The confirmed amount is locked: later price changes don't affect it.
--   3. Customer pays the whole month up front with bKash (SSLCommerz); the
--      Edge Function records it.                        status = pending_approval
--      The Admin sees who has paid.
--   4. Admin gives the final approval (approve_ration) → active, one month
--      starts today (starts_on … ends_on); the customer gets the "Daily Basket
--      Monthly" tab and a "Ration" badge. Or rejects (reject_ration) →
--      rejected + refund.
--   5. While active the customer's ration dashboard shows the product for each
--      allotment. Budget items (vegetables per day, meat and fish per week)
--      are filled by the customer with any products from the item's category
--      up to the budget (save_ration_picks).
--   6. After ends_on the ration counts as expired; the customer can renew.
--
-- Prices come from the product list
--   Each ration item (milk, oil, salt, sugar, onion, garlic, eggs) is linked to
--   a product; the ration price per unit = the product's regular price ÷
--   product_qty (how many kg / L / pcs one product contains; e.g. "Soybean Oil
--   (5 L)" ৳850 → product_qty 5 → ৳170 per litre). Change a product's price in
--   the product list and the ration price follows. Items without a linked
--   product (sugar and garlic until the Inventory Manager adds them) are
--   hidden from customers until the Admin links one (Admin → Ration → settings).
--   Vegetables (per day), meat and fish (per week) are budgets in BDT, not
--   products: the customer spends the budget on any product in the item's
--   category (category_id; vegetables → Fresh Vegetables, meat and fish →
--   Meat & Fish until the Inventory Manager splits them).
--
-- Charge = Σ quantity × unit price × periods in the month
--   (per day → 30 days, per week → 4 deliveries, per month → 1)
--   minus the flat subscriber discount (ration_settings.discount_percent).
--   The discount rate is copied into each subscription when it is applied for,
--   so a running subscription keeps its rate; a new rate set by the Admin
--   applies to subscriptions applied for (or renewed) after the change.
-- =============================================================================

-- 1. What can be ordered ---------------------------------------------------------
create table if not exists public.ration_items (
  key         text primary key,
  name        text not null,
  period      text not null check (period in ('day','week','month')),
  unit        text not null,
  options     numeric[] not null check (cardinality(options) > 0),
  product_id  uuid references public.products(id) on delete set null,
  product_qty numeric(10,3) not null default 1 check (product_qty > 0),
  category_id uuid references public.categories(id) on delete set null,  -- budget items only
  sort_order  int not null default 0,
  is_active   boolean not null default true
);
-- Upgrade from the first version (fixed prices, no eggs).
alter table public.ration_items add column if not exists product_id  uuid references public.products(id) on delete set null;
alter table public.ration_items add column if not exists product_qty numeric(10,3) not null default 1;
alter table public.ration_items add column if not exists category_id uuid references public.categories(id) on delete set null;
alter table public.ration_items drop column if exists unit_price;
alter table public.ration_items drop constraint if exists ration_items_unit_check;
alter table public.ration_items add constraint ration_items_unit_check check (unit in ('L','kg','pc','BDT'));

insert into public.ration_items (key, name, period, unit, options, sort_order) values
  ('milk',       'Milk',               'day',   'L',   '{0.5,1,1.5}',                       1),
  ('oil',        'Edible oil',         'day',   'L',   '{0.1,0.25,0.5}',                    2),
  ('eggs',       'Eggs',               'day',   'pc',  '{1,2,3,4,5,6,7,8,9,10,11,12}',      3),
  ('salt',       'Salt',               'month', 'kg',  '{2,3,4,5}',                         4),
  ('sugar',      'Sugar',              'month', 'kg',  '{1,2,3,4,5}',                       5),
  ('onion',      'Onion',              'month', 'kg',  '{5,6,7,8,9,10}',                    6),
  ('garlic',     'Garlic',             'month', 'kg',  '{3,4,5,6}',                         7),
  ('vegetables', 'Regular vegetables', 'month', 'BDT', '{200,250,300,350,400,450,500}',     8),
  ('meat',       'Meat',               'week',  'BDT', '{500,1000,1500,2000,2500,3000,3500,4000,4500,5000}', 9),
  ('fish',       'Fish',               'week',  'BDT', '{500,1000,1500,2000,2500,3000,3500,4000,4500,5000}', 10)
on conflict (key) do nothing;

-- Vegetables are a DAILY budget (৳200–500 a day, charged for 30 days).
update public.ration_items set period = 'day' where key = 'vegetables' and period <> 'day';

-- Budget items spend on a category (never overwrites a choice the Admin made).
update public.ration_items i
   set category_id = (select id from public.categories where name = 'Fresh Vegetables' limit 1)
 where i.key = 'vegetables' and i.category_id is null;
update public.ration_items i
   set category_id = (select id from public.categories where name = 'Meat & Fish' limit 1)
 where i.key in ('meat', 'fish') and i.category_id is null;

-- Link each item to the matching product, where one exists (never overwrites a
-- link the Admin chose). product_qty = how much of the item one product holds.
do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('milk',   'Fresh Milk%',   1),
      ('oil',    'Soybean Oil%',  5),
      ('eggs',   'Farm Eggs%',   12),
      ('salt',   'Salt%',         1),
      ('sugar',  'Sugar%',        1),
      ('onion',  'Onion%',        1),
      ('garlic', 'Garlic%',       1)
    ) as t(item_key, pattern, qty)
  loop
    update public.ration_items i
       set product_id  = p.id,
           product_qty = r.qty
      from (select id from public.products
             where name ilike r.pattern order by created_at limit 1) p
     where i.key = r.item_key and i.product_id is null;
  end loop;
end $$;

-- 1b. Subscriber discount: one flat rate for every ration ------------------------
create table if not exists public.ration_settings (
  id               boolean primary key default true check (id),   -- single row
  discount_percent numeric(5,2) not null default 0
                   check (discount_percent >= 0 and discount_percent <= 100),
  updated_at       timestamptz not null default now()
);
insert into public.ration_settings (id) values (true) on conflict (id) do nothing;

-- 1c. What customers see: items with their live price from the product list ----------
create or replace view public.ration_menu as
select i.key, i.name, i.period, i.unit, i.options, i.sort_order,
       case when i.unit = 'BDT' then 1::numeric
            else round(p.price / i.product_qty, 4) end            as unit_price,
       (i.unit = 'BDT' or coalesce(p.is_available, false))        as orderable,
       i.product_id, i.product_qty, i.category_id
  from public.ration_items i
  left join public.products p on p.id = i.product_id
 where i.is_active;

-- 2. Subscriptions -----------------------------------------------------------------
create table if not exists public.ration_subscriptions (
  id               uuid primary key default gen_random_uuid(),
  customer_id      uuid not null references auth.users(id) on delete cascade,
  -- Snapshot of who applied, so the Admin sees the details with the request.
  customer_name    text,
  customer_phone   text,
  delivery_address text not null,
  items            jsonb not null,           -- [{key,name,unit,period,qty,unit_price,periods,line_total}]
  subtotal_amount  numeric(12,2),            -- before the subscriber discount
  discount_percent numeric(5,2) not null default 0,
  discount_amount  numeric(12,2) not null default 0,
  total_amount     numeric(12,2) not null check (total_amount > 0),   -- what is paid
  status           text not null default 'pending_review'
                   check (status in ('pending_review','awaiting_payment','pending_approval',
                                     'active','rejected','cancelled','expired')),
  confirmed_at     timestamptz,              -- the Admin accepted the application
  paid_amount      numeric(12,2) not null default 0,
  paid_at          timestamptz,
  starts_on        date,
  ends_on          date,
  approved_at      timestamptz,
  approved_by      uuid references auth.users(id),
  rejected_reason  text,
  refund_status    text check (refund_status is null
                               or refund_status in ('pending','processing','refunded','failed')),
  refunded_amount  numeric(12,2) not null default 0,
  refunded_at      timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
-- Upgrade from the earlier version (applications went straight to payment).
alter table public.ration_subscriptions add column if not exists confirmed_at timestamptz;
alter table public.ration_subscriptions alter column status set default 'pending_review';
alter table public.ration_subscriptions drop constraint if exists ration_subscriptions_status_check;
alter table public.ration_subscriptions add constraint ration_subscriptions_status_check
  check (status in ('pending_review','awaiting_payment','pending_approval',
                    'active','rejected','cancelled','expired'));
alter table public.ration_subscriptions add column if not exists subtotal_amount  numeric(12,2);
alter table public.ration_subscriptions add column if not exists discount_percent numeric(5,2) not null default 0;
alter table public.ration_subscriptions add column if not exists discount_amount  numeric(12,2) not null default 0;
create index if not exists ration_subs_customer_idx on public.ration_subscriptions(customer_id, created_at desc);
create index if not exists ration_subs_status_idx   on public.ration_subscriptions(status, created_at desc);
-- One ration in progress per customer.
drop index if exists public.ration_subs_one_open_idx;
create unique index ration_subs_one_open_idx
  on public.ration_subscriptions(customer_id)
  where status in ('pending_review','awaiting_payment','pending_approval','active');

-- 3. Payments (written only by the Edge Function) -----------------------------------
create table if not exists public.ration_payments (
  id               uuid primary key default gen_random_uuid(),
  ration_id        uuid not null references public.ration_subscriptions(id) on delete cascade,
  tran_id          text not null unique,
  amount           numeric(12,2) not null check (amount > 0),
  method           text,
  status           text not null default 'initiated'
                   check (status in ('initiated','paid','failed','cancelled')),
  val_id           text,
  card_type        text,
  bank_tran_id     text,
  refund_status    text check (refund_status is null
                               or refund_status in ('pending','processing','refunded','failed')),
  refund_trans_id  text,
  refund_ref_id    text,
  refund_error     text,
  refunded_at      timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists ration_payments_ration_idx on public.ration_payments(ration_id, created_at desc);

-- 3b. The customer's standing picks for budget items ----------------------------------
-- e.g. "vegetables: 2 kg potato, 500 g tomato" — what is delivered each time,
-- within the item's budget. qty is grams for weight products, pieces otherwise.
create table if not exists public.ration_picks (
  id          uuid primary key default gen_random_uuid(),
  ration_id   uuid not null references public.ration_subscriptions(id) on delete cascade,
  item_key    text not null references public.ration_items(key) on delete cascade,
  product_id  uuid not null references public.products(id) on delete cascade,
  qty         integer not null check (qty > 0),
  updated_at  timestamptz not null default now(),
  unique (ration_id, item_key, product_id)
);
create index if not exists ration_picks_ration_idx on public.ration_picks(ration_id);

-- 4. Access ---------------------------------------------------------------------------
alter table public.ration_picks         enable row level security;
alter table public.ration_items         enable row level security;
alter table public.ration_settings      enable row level security;
alter table public.ration_subscriptions enable row level security;
alter table public.ration_payments      enable row level security;

revoke all on public.ration_items, public.ration_settings, public.ration_picks,
              public.ration_subscriptions, public.ration_payments from anon, authenticated;
grant select on public.ration_picks to authenticated;   -- written only by save_ration_picks
grant select on public.ration_menu to anon, authenticated;
grant select on public.ration_settings to anon, authenticated;
grant update (discount_percent, updated_at) on public.ration_settings to authenticated;  -- RLS: admin only
grant select on public.ration_items to authenticated;                                    -- RLS: admin only
grant update (product_id, product_qty, category_id, is_active) on public.ration_items to authenticated;
grant select on public.ration_subscriptions, public.ration_payments to authenticated;

grant usage on schema public to service_role;
grant select, update on public.ration_subscriptions to service_role;
grant select, insert, update on public.ration_payments to service_role;

drop policy if exists ration_items_select on public.ration_items;
drop policy if exists ration_items_admin_select on public.ration_items;
create policy ration_items_admin_select on public.ration_items for select to authenticated
  using (public.is_admin());
drop policy if exists ration_items_admin_update on public.ration_items;
create policy ration_items_admin_update on public.ration_items for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists ration_settings_select on public.ration_settings;
create policy ration_settings_select on public.ration_settings for select using (true);
drop policy if exists ration_settings_admin_update on public.ration_settings;
create policy ration_settings_admin_update on public.ration_settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists ration_subs_select on public.ration_subscriptions;
create policy ration_subs_select on public.ration_subscriptions for select to authenticated
  using (customer_id = auth.uid() or public.is_admin());

drop policy if exists ration_picks_select on public.ration_picks;
create policy ration_picks_select on public.ration_picks for select to authenticated
  using (exists (select 1 from public.ration_subscriptions s
                  where s.id = ration_picks.ration_id
                    and (s.customer_id = auth.uid() or public.is_admin())));

drop policy if exists ration_payments_select on public.ration_payments;
create policy ration_payments_select on public.ration_payments for select to authenticated
  using (exists (select 1 from public.ration_subscriptions s
                  where s.id = ration_payments.ration_id
                    and (s.customer_id = auth.uid() or public.is_admin())));

-- 5. Customer: apply ----------------------------------------------------------------------
-- p_items: [{"key":"milk","qty":1}, …]. Returns the new subscription row.
create or replace function public.apply_ration(p_items jsonb, p_address text)
returns public.ration_subscriptions
language plpgsql security definer set search_path = public as $$
declare
  v_uid      uuid := auth.uid();
  v_item     jsonb;
  v_def      public.ration_items%rowtype;
  v_price    numeric;
  v_qty      numeric;
  v_unit     numeric;
  v_periods  int;
  v_line     numeric;
  v_lines    jsonb := '[]'::jsonb;
  v_subtotal numeric := 0;
  v_seen     text[] := '{}';
  v_rate     numeric;
  v_discount numeric;
  v_total    numeric;
  v_profile  public.profiles%rowtype;
  v_row      public.ration_subscriptions;
begin
  if v_uid is null then
    raise exception 'Please sign in to apply for a monthly ration';
  end if;
  if p_address is null or length(btrim(p_address)) < 5 then
    raise exception 'Please enter your delivery address';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Choose at least one item';
  end if;

  -- Finished rations are marked expired. Only one ration at a time: an unpaid
  -- earlier application is replaced; a paid or running one blocks a new one.
  update public.ration_subscriptions set status = 'expired', updated_at = now()
   where customer_id = v_uid and status = 'active' and ends_on < current_date;
  if exists (select 1 from public.ration_subscriptions
              where customer_id = v_uid and status in ('pending_approval','active')) then
    raise exception 'You already have a monthly ration. You can apply again when it ends.';
  end if;
  update public.ration_subscriptions set status = 'cancelled', updated_at = now()
   where customer_id = v_uid and status in ('pending_review','awaiting_payment')
     and paid_amount = 0;
  if exists (select 1 from public.ration_subscriptions
              where customer_id = v_uid and status in ('pending_review','awaiting_payment')) then
    raise exception 'Your earlier application is still being processed';
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    select * into v_def from public.ration_items
     where key = v_item->>'key' and is_active;
    if not found then
      raise exception 'Unknown ration item: %', coalesce(v_item->>'key', '?');
    end if;
    if v_def.key = any (v_seen) then
      raise exception '% is listed twice', v_def.name;
    end if;
    v_seen := v_seen || v_def.key;

    v_qty := (v_item->>'qty')::numeric;
    if v_qty is null or not (v_qty = any (v_def.options)) then
      raise exception 'That amount of % is not available', v_def.name;
    end if;

    -- Unit price from the product list (BDT items are the amount itself).
    if v_def.unit = 'BDT' then
      v_unit := 1;
    else
      select p.price into v_price from public.products p
       where p.id = v_def.product_id and p.is_available;
      if v_price is null then
        raise exception '% is not available right now', v_def.name;
      end if;
      v_unit := round(v_price / v_def.product_qty, 4);
    end if;

    v_periods := case v_def.period when 'day' then 30 when 'week' then 4 else 1 end;
    v_line := round(v_qty * v_unit * v_periods, 2);
    v_subtotal := v_subtotal + v_line;
    v_lines := v_lines || jsonb_build_object(
      'key', v_def.key, 'name', v_def.name, 'unit', v_def.unit, 'period', v_def.period,
      'qty', v_qty, 'unit_price', v_unit, 'periods', v_periods, 'line_total', v_line);
  end loop;

  -- Flat subscriber discount, copied into this subscription.
  select coalesce(discount_percent, 0) into v_rate from public.ration_settings limit 1;
  v_rate := coalesce(v_rate, 0);
  v_discount := round(v_subtotal * v_rate / 100, 2);
  v_total := v_subtotal - v_discount;
  if v_total <= 0 then
    raise exception 'Choose at least one item';
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  insert into public.ration_subscriptions
    (customer_id, customer_name, customer_phone, delivery_address, items,
     subtotal_amount, discount_percent, discount_amount, total_amount)
  values
    (v_uid, v_profile.full_name, v_profile.phone, btrim(p_address), v_lines,
     v_subtotal, v_rate, v_discount, v_total)
  returning * into v_row;
  return v_row;
end $$;

-- Customer: give up on an application that is not paid yet.
create or replace function public.cancel_ration_application(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.ration_subscriptions set status = 'cancelled', updated_at = now()
   where id = p_id and customer_id = auth.uid()
     and status in ('pending_review','awaiting_payment') and paid_amount = 0;
  if not found then
    raise exception 'This application can no longer be cancelled';
  end if;
end $$;

-- 6. Admin: confirm / approve / reject ----------------------------------------------------------
-- Step 1: the Admin reviews an application and accepts it; the customer can
-- then pay the locked amount.
create or replace function public.confirm_ration(p_id uuid)
returns public.ration_subscriptions
language plpgsql security definer set search_path = public as $$
declare v_row public.ration_subscriptions;
begin
  if not public.is_admin() then raise exception 'Only an admin can confirm a ration'; end if;
  update public.ration_subscriptions
     set status = 'awaiting_payment', confirmed_at = now(), updated_at = now()
   where id = p_id and status = 'pending_review'
  returning * into v_row;
  if not found then raise exception 'Only a new application can be confirmed'; end if;
  return v_row;
end $$;

-- Step 2 (after the customer paid): the final approval starts the month.
create or replace function public.approve_ration(p_id uuid)
returns public.ration_subscriptions
language plpgsql security definer set search_path = public as $$
declare v_row public.ration_subscriptions;
begin
  if not public.is_admin() then raise exception 'Only an admin can approve a ration'; end if;
  update public.ration_subscriptions
     set status = 'active', approved_at = now(), approved_by = auth.uid(),
         starts_on = current_date, ends_on = (current_date + interval '1 month')::date,
         updated_at = now()
   where id = p_id and status = 'pending_approval'
  returning * into v_row;
  if not found then raise exception 'Only a paid application waiting for approval can be approved'; end if;
  return v_row;
end $$;

create or replace function public.reject_ration(p_id uuid, p_reason text)
returns public.ration_subscriptions
language plpgsql security definer set search_path = public as $$
declare v_row public.ration_subscriptions;
begin
  if not public.is_admin() then raise exception 'Only an admin can reject a ration'; end if;
  update public.ration_subscriptions
     set status = 'rejected', rejected_reason = nullif(btrim(coalesce(p_reason, '')), ''),
         refund_status = case when paid_amount > 0 then 'pending' else null end,
         updated_at = now()
   where id = p_id and status in ('pending_review','awaiting_payment','pending_approval')
  returning * into v_row;
  if not found then raise exception 'This application can no longer be rejected'; end if;
  update public.ration_payments set refund_status = 'pending', updated_at = now()
   where ration_id = p_id and status = 'paid' and refund_status is null;
  return v_row;
end $$;

-- Admin: a refund made by hand in the SSLCommerz merchant panel.
create or replace function public.mark_ration_refunded(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only an admin can do this'; end if;
  update public.ration_payments
     set refund_status = 'refunded', refunded_at = now(), refund_error = null, updated_at = now()
   where ration_id = p_id and status = 'paid' and refund_status is distinct from 'refunded';
  update public.ration_subscriptions
     set refund_status = 'refunded', refunded_amount = paid_amount, refunded_at = now(), updated_at = now()
   where id = p_id and status = 'rejected' and paid_amount > 0;
end $$;

-- 6b. Customer: spend a budget item on products ---------------------------------------------------
-- All categories under (and including) p_root.
create or replace function public.ration_category_ids(p_root uuid)
returns setof uuid language sql stable set search_path = public as $$
  with recursive tree(id) as (
    select c.id from public.categories c where c.id = p_root
    union all
    select c.id from public.categories c join tree t on c.parent_id = t.id
  )
  select id from tree;
$$;

-- p_picks: [{"product_id": "...", "qty": 500}, …] — qty in grams for weight
-- products, pieces otherwise. The whole list replaces the item's earlier picks
-- and must cost no more than the item's budget (regular prices).
create or replace function public.save_ration_picks(p_ration_id uuid, p_item_key text, p_picks jsonb)
returns numeric
language plpgsql security definer set search_path = public as $$
declare
  v_uid    uuid := auth.uid();
  v_sub    public.ration_subscriptions%rowtype;
  v_def    public.ration_items%rowtype;
  v_budget numeric;
  v_pick   jsonb;
  v_prod   public.products%rowtype;
  v_qty    integer;
  v_cost   numeric;
  v_total  numeric := 0;
  v_seen   uuid[] := '{}';
begin
  select * into v_sub from public.ration_subscriptions where id = p_ration_id;
  if not found or v_sub.customer_id is distinct from v_uid then
    raise exception 'Ration not found';
  end if;
  if v_sub.status <> 'active' or v_sub.ends_on < current_date then
    raise exception 'Your monthly ration is not active';
  end if;

  select * into v_def from public.ration_items where key = p_item_key;
  if not found or v_def.unit <> 'BDT' then
    raise exception 'You cannot choose products for this item';
  end if;
  select (e->>'qty')::numeric into v_budget
    from jsonb_array_elements(v_sub.items) e where e->>'key' = p_item_key;
  if v_budget is null then
    raise exception 'This item is not part of your ration';
  end if;
  if v_def.category_id is null then
    raise exception 'Products for this item are not set up yet';
  end if;

  if p_picks is null or jsonb_typeof(p_picks) <> 'array' then
    raise exception 'Invalid selection';
  end if;
  for v_pick in select * from jsonb_array_elements(p_picks) loop
    select * into v_prod from public.products where id = (v_pick->>'product_id')::uuid;
    if not found or not v_prod.is_available then
      raise exception 'A chosen product is not available';
    end if;
    if not (v_prod.category_id in (select public.ration_category_ids(v_def.category_id))) then
      raise exception '% is not part of %', v_prod.name, v_def.name;
    end if;
    if v_prod.id = any (v_seen) then
      raise exception '% is chosen twice', v_prod.name;
    end if;
    v_seen := v_seen || v_prod.id;
    v_qty := (v_pick->>'qty')::integer;
    if v_qty is null or v_qty <= 0 then
      raise exception 'Choose a quantity for %', v_prod.name;
    end if;
    -- Weight products are priced per kg and chosen in grams.
    v_cost := case when v_prod.unit_type = 'weight'
                   then v_prod.price * v_qty / 1000.0
                   else v_prod.price * v_qty end;
    v_total := v_total + v_cost;
  end loop;

  v_total := round(v_total, 2);
  if v_total > v_budget then
    raise exception 'Your choice costs % but your budget is %', v_total, v_budget;
  end if;

  delete from public.ration_picks where ration_id = p_ration_id and item_key = p_item_key;
  insert into public.ration_picks (ration_id, item_key, product_id, qty)
  select p_ration_id, p_item_key, (e->>'product_id')::uuid, (e->>'qty')::integer
    from jsonb_array_elements(p_picks) e;
  return v_total;
end $$;

grant execute on function public.ration_category_ids(uuid)                 to authenticated;
grant execute on function public.save_ration_picks(uuid, text, jsonb)      to authenticated;
grant execute on function public.confirm_ration(uuid)                      to authenticated;
grant execute on function public.apply_ration(jsonb, text)          to authenticated;
grant execute on function public.cancel_ration_application(uuid)    to authenticated;
grant execute on function public.approve_ration(uuid)               to authenticated;
grant execute on function public.reject_ration(uuid, text)          to authenticated;
grant execute on function public.mark_ration_refunded(uuid)         to authenticated;

-- =============================================================================
-- 8. Skipping days, the daily delivery list and stock
-- =============================================================================
-- Skipping: a customer can skip a delivery day (everything due that day) up to
-- 8 pm the day before, at most 7 days per ration. Each skipped day is added to
-- the END of the ration (ends_on + 1), so the customer still gets a full month.
-- Delivery list: for a date, who gets what (daily items every day, weekly items
-- every 7 days from the start date, monthly items on the start date), minus
-- skipped days. Staff (Admin, Inventory Manager) and delivery people can see it
-- and mark a customer delivered.
-- Stock: marking a delivery takes the delivered products out of stock. A daily
-- litre of oil is a fraction of a 5 L bottle, so the fractions are carried in
-- ration_stock_carry and whole units are deducted once they add up.
-- Times are Bangladesh time (Asia/Dhaka).

create table if not exists public.ration_skips (
  id         uuid primary key default gen_random_uuid(),
  ration_id  uuid not null references public.ration_subscriptions(id) on delete cascade,
  skip_date  date not null,
  created_at timestamptz not null default now(),
  unique (ration_id, skip_date)
);

create table if not exists public.ration_deliveries (
  id            uuid primary key default gen_random_uuid(),
  ration_id     uuid not null references public.ration_subscriptions(id) on delete cascade,
  delivery_date date not null,
  delivered_by  uuid references auth.users(id),
  delivered_at  timestamptz not null default now(),
  unique (ration_id, delivery_date)
);

create table if not exists public.ration_stock_carry (
  product_id uuid primary key references public.products(id) on delete cascade,
  carry      numeric(14,4) not null default 0
);

alter table public.ration_skips       enable row level security;
alter table public.ration_deliveries  enable row level security;
alter table public.ration_stock_carry enable row level security;
revoke all on public.ration_skips, public.ration_deliveries, public.ration_stock_carry
  from anon, authenticated;
grant select on public.ration_skips, public.ration_deliveries to authenticated;

drop policy if exists ration_skips_select on public.ration_skips;
create policy ration_skips_select on public.ration_skips for select to authenticated
  using (public.is_admin() or exists (select 1 from public.ration_subscriptions s
                                       where s.id = ration_skips.ration_id and s.customer_id = auth.uid()));
drop policy if exists ration_deliveries_select on public.ration_deliveries;
create policy ration_deliveries_select on public.ration_deliveries for select to authenticated
  using (public.is_admin() or exists (select 1 from public.ration_subscriptions s
                                       where s.id = ration_deliveries.ration_id and s.customer_id = auth.uid()));

-- Who may see the delivery list and mark deliveries.
create or replace function public.can_run_ration_deliveries()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_staff() or public.is_delivery();
$$;
grant execute on function public.can_run_ration_deliveries() to authenticated;

-- Customer: skip / un-skip a delivery day ----------------------------------------------------------
create or replace function public.skip_ration_day(p_ration_id uuid, p_date date)
returns date
language plpgsql security definer set search_path = public as $$
declare
  v_sub    public.ration_subscriptions%rowtype;
  v_now    timestamp := now() at time zone 'Asia/Dhaka';
  v_min    date;
  v_count  int;
  v_end    date;
begin
  select * into v_sub from public.ration_subscriptions where id = p_ration_id;
  if not found or v_sub.customer_id is distinct from auth.uid() then
    raise exception 'Ration not found';
  end if;
  if v_sub.status <> 'active' then
    raise exception 'Your monthly ration is not active';
  end if;
  v_min := v_now::date + case when v_now::time >= time '20:00' then 2 else 1 end;
  if p_date < v_min then
    raise exception 'A day can be skipped until 8 pm the day before';
  end if;
  if p_date < v_sub.starts_on or p_date > v_sub.ends_on then
    raise exception 'That day is outside your ration';
  end if;
  select count(*) into v_count from public.ration_skips where ration_id = p_ration_id;
  if v_count >= 7 then
    raise exception 'You can skip at most 7 days in a month';
  end if;
  insert into public.ration_skips (ration_id, skip_date) values (p_ration_id, p_date)
    on conflict do nothing;
  if not found then
    raise exception 'That day is already skipped';
  end if;
  update public.ration_subscriptions set ends_on = ends_on + 1, updated_at = now()
   where id = p_ration_id returning ends_on into v_end;
  return v_end;
end $$;

create or replace function public.unskip_ration_day(p_ration_id uuid, p_date date)
returns date
language plpgsql security definer set search_path = public as $$
declare
  v_sub public.ration_subscriptions%rowtype;
  v_now timestamp := now() at time zone 'Asia/Dhaka';
  v_min date;
  v_end date;
begin
  select * into v_sub from public.ration_subscriptions where id = p_ration_id;
  if not found or v_sub.customer_id is distinct from auth.uid() then
    raise exception 'Ration not found';
  end if;
  -- (computed first: a CASE inside "IF … THEN" confuses the PL/pgSQL parser)
  v_min := v_now::date + case when v_now::time >= time '20:00' then 2 else 1 end;
  if p_date < v_min then
    raise exception 'It is too late to change that day';
  end if;
  delete from public.ration_skips where ration_id = p_ration_id and skip_date = p_date;
  if not found then
    raise exception 'That day was not skipped';
  end if;
  update public.ration_subscriptions set ends_on = ends_on - 1, updated_at = now()
   where id = p_ration_id returning ends_on into v_end;
  return v_end;
end $$;

-- What is due for one ration on one day (no skips, nothing outside the period).
-- Each line: item, key, kind (fixed | pick | pick_missing), product, product_id,
-- qty + unit (fixed) or qty + unit_type (pick), stock_units (grams / pieces).
create or replace function public._ration_due_lines(p_ration_id uuid, p_date date)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_sub  public.ration_subscriptions%rowtype;
  v_line jsonb;
  v_def  public.ration_items%rowtype;
  v_prod public.products%rowtype;
  v_days int;
  v_due  boolean;
  v_qty  numeric;
  v_out  jsonb := '[]'::jsonb;
  r      record;
  v_any  boolean;
begin
  select * into v_sub from public.ration_subscriptions where id = p_ration_id;
  if not found or v_sub.status <> 'active'
     or p_date < v_sub.starts_on or p_date > v_sub.ends_on then
    return '[]'::jsonb;
  end if;
  if exists (select 1 from public.ration_skips where ration_id = p_ration_id and skip_date = p_date) then
    return '[]'::jsonb;
  end if;
  v_days := p_date - v_sub.starts_on;

  for v_line in select * from jsonb_array_elements(v_sub.items) loop
    v_due := case v_line->>'period'
               when 'day'  then true
               when 'week' then v_days % 7 = 0
               else v_days = 0 end;
    continue when not v_due;
    v_qty := (v_line->>'qty')::numeric;

    if v_line->>'unit' = 'BDT' then
      v_any := false;
      for r in
        select p.id, p.name, p.unit_type, rp.qty
          from public.ration_picks rp join public.products p on p.id = rp.product_id
         where rp.ration_id = p_ration_id and rp.item_key = v_line->>'key'
         order by p.name
      loop
        v_any := true;
        v_out := v_out || jsonb_build_object(
          'item', v_line->>'name', 'key', v_line->>'key', 'kind', 'pick',
          'product_id', r.id, 'product', r.name, 'qty', r.qty,
          'unit_type', r.unit_type, 'stock_units', r.qty);
      end loop;
      if not v_any then
        v_out := v_out || jsonb_build_object(
          'item', v_line->>'name', 'key', v_line->>'key', 'kind', 'pick_missing',
          'budget', v_qty);
      end if;
    else
      select * into v_def from public.ration_items where key = v_line->>'key';
      select * into v_prod from public.products where id = v_def.product_id;
      v_out := v_out || jsonb_build_object(
        'item', v_line->>'name', 'key', v_line->>'key', 'kind', 'fixed',
        'product_id', v_prod.id, 'product', v_prod.name,
        'qty', v_qty, 'unit', v_line->>'unit',
        'stock_units', case when v_prod.id is null then 0
                            else v_qty / v_def.product_qty
                                 * case when v_prod.unit_type = 'weight' then 1000 else 1 end end);
    end if;
  end loop;
  return v_out;
end $$;

-- The delivery list for a day.
create or replace function public.ration_deliveries_for(p_date date)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_out jsonb;
begin
  if not public.can_run_ration_deliveries() then
    raise exception 'Only staff and delivery people can see the delivery list';
  end if;
  select coalesce(jsonb_agg(x.j order by x.n), '[]'::jsonb) into v_out
    from (
      select lower(coalesce(s.customer_name, '')) as n,
             jsonb_build_object(
               'ration_id', s.id,
               'customer_name', s.customer_name,
               'customer_phone', s.customer_phone,
               'address', s.delivery_address,
               'delivered', exists (select 1 from public.ration_deliveries d
                                     where d.ration_id = s.id and d.delivery_date = p_date),
               'skipped', exists (select 1 from public.ration_skips k
                                   where k.ration_id = s.id and k.skip_date = p_date),
               'lines', public._ration_due_lines(s.id, p_date)) as j
        from public.ration_subscriptions s
       where s.status = 'active' and p_date between s.starts_on and s.ends_on
    ) x
   where jsonb_array_length(x.j->'lines') > 0 or (x.j->>'skipped')::boolean;
  return v_out;
end $$;

-- Takes whole units out of stock; fractions wait in ration_stock_carry.
create or replace function public._ration_use_stock(p_product uuid, p_units numeric)
returns void language plpgsql security definer set search_path = public as $$
declare v_carry numeric; v_whole bigint;
begin
  if p_product is null or p_units is null or p_units <= 0 then return; end if;
  insert into public.ration_stock_carry (product_id, carry) values (p_product, p_units)
  on conflict (product_id) do update set carry = public.ration_stock_carry.carry + p_units
  returning carry into v_carry;
  v_whole := floor(v_carry);
  if v_whole > 0 then
    update public.products
       set stock_quantity = greatest(stock_quantity - v_whole::int, 0)
     where id = p_product;
    update public.ration_stock_carry set carry = carry - v_whole where product_id = p_product;
  end if;
end $$;

-- A delivery person / staff marks one customer's delivery as done.
create or replace function public.mark_ration_delivered(p_ration_id uuid, p_date date)
returns void
language plpgsql security definer set search_path = public as $$
declare v_lines jsonb; v_line jsonb;
begin
  if not public.can_run_ration_deliveries() then
    raise exception 'Only staff and delivery people can do this';
  end if;
  if p_date > (now() at time zone 'Asia/Dhaka')::date then
    raise exception 'A future delivery cannot be marked as done';
  end if;
  v_lines := public._ration_due_lines(p_ration_id, p_date);
  if jsonb_array_length(v_lines) = 0 then
    raise exception 'Nothing is due for this customer on that day';
  end if;
  insert into public.ration_deliveries (ration_id, delivery_date, delivered_by)
  values (p_ration_id, p_date, auth.uid())
  on conflict do nothing;
  if not found then
    raise exception 'This delivery is already marked as done';
  end if;
  for v_line in select * from jsonb_array_elements(v_lines) loop
    if v_line->>'product_id' is not null then
      perform public._ration_use_stock((v_line->>'product_id')::uuid,
                                        (v_line->>'stock_units')::numeric);
    end if;
  end loop;
end $$;

grant execute on function public.skip_ration_day(uuid, date)       to authenticated;
grant execute on function public.unskip_ration_day(uuid, date)     to authenticated;
grant execute on function public.ration_deliveries_for(date)       to authenticated;
grant execute on function public.mark_ration_delivered(uuid, date) to authenticated;

-- =============================================================================
-- 9. Meat and Fish become separate categories
-- =============================================================================
-- So the meat budget buys meat and the fish budget buys fish. Products under
-- "Meat & Fish" move into Meat or Fish by name; the ration items follow.
do $$
declare
  v_parent uuid;
  v_meat   uuid;
  v_fish   uuid;
begin
  select id into v_parent from public.categories where name = 'Meat & Fish' limit 1;
  if v_parent is null then return; end if;

  select id into v_meat from public.categories where name = 'Meat' and parent_id = v_parent limit 1;
  if v_meat is null then
    insert into public.categories (name, parent_id, sort_order) values ('Meat', v_parent, 1)
    returning id into v_meat;
  end if;
  select id into v_fish from public.categories where name = 'Fish' and parent_id = v_parent limit 1;
  if v_fish is null then
    insert into public.categories (name, parent_id, sort_order) values ('Fish', v_parent, 2)
    returning id into v_fish;
  end if;

  update public.products set category_id = v_fish
   where category_id = v_parent
     and name ~* '(fish|rui|katla|ilish|hilsa|pangas|tilapia|koi|magur|shing|shrimp|prawn|chingri|pabda|boal)';
  update public.products set category_id = v_meat where category_id = v_parent;

  update public.ration_items set category_id = v_meat where key = 'meat' and category_id = v_parent;
  update public.ration_items set category_id = v_fish where key = 'fish' and category_id = v_parent;
end $$;

-- 7. Realtime (the customer's tab appears the moment the Admin approves) ------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public'
                        and tablename = 'ration_subscriptions') then
    alter publication supabase_realtime add table public.ration_subscriptions;
  end if;
end $$;
