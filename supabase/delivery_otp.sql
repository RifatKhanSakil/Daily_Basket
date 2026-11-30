-- =============================================================================
-- Daily Basket — delivery confirmation code (OTP) and delivery staff.
-- Run once in Supabase → SQL Editor (after schema.sql and online_payments.sql).
-- Safe to run again.
--
--  * When the store dispatches an order (packed → out_for_delivery) the
--    database creates a 4-digit code. Only the customer who placed the order
--    can read it; staff and delivery people never see it.
--  * At the door the customer tells the code to the delivery person, who
--    enters it (confirm_delivery). A correct code marks the order delivered,
--    and the store sees it straight away. Nobody can mark an order delivered
--    without the code.
--  * 5 wrong codes lock the order for 15 minutes.
--  * New role 'delivery' for delivery people: they see orders that are out
--    for delivery (and the ones delivered in the last 24 hours) and confirm
--    them with the code. Make an account a delivery person in the SQL Editor:
--      update public.profiles set role = 'delivery'
--       where id = (select id from auth.users where email = 'rider@example.com');
-- =============================================================================

-- 1. The 'delivery' role -------------------------------------------------------
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('customer','inventory_manager','admin','delivery')) not valid;

create or replace function public.is_delivery()
returns boolean language sql stable security definer set search_path = public as $$
  select public.current_app_role() = 'delivery';
$$;
grant execute on function public.is_delivery() to anon, authenticated;

-- Delivery people see what they have to deliver (and what they just did).
drop policy if exists orders_select_delivery on public.orders;
create policy orders_select_delivery on public.orders for select to authenticated
  using (public.is_delivery()
         and (status = 'out_for_delivery'
              or (status = 'delivered' and delivered_at > now() - interval '24 hours')));

drop policy if exists order_items_select_delivery on public.order_items;
create policy order_items_select_delivery on public.order_items for select to authenticated
  using (public.is_delivery()
         and exists (select 1 from public.orders o
                      where o.id = order_items.order_id
                        and (o.status = 'out_for_delivery'
                             or (o.status = 'delivered'
                                 and o.delivered_at > now() - interval '24 hours'))));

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

-- 4. Staff can no longer set "delivered" by hand: only confirm_delivery can ---------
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
      -- customer's delivery code (confirm_delivery).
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

-- Live updates: customers see their code appear the moment the order is dispatched.
do $$
begin
  alter publication supabase_realtime add table public.order_delivery_codes;
exception when others then null;
end $$;
