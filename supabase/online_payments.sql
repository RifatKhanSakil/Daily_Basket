-- =============================================================================
-- Daily Basket — online payments (bKash / card / internet banking through
-- SSLCommerz). Run once in Supabase → SQL Editor. Safe to run again.
--
--  * order_payments: one row per payment attempt. Only the server (the
--    "sslcommerz" Edge Function, using the service role) writes it, after
--    checking the payment with SSLCommerz. Customers and staff can read it.
--  * orders.paid_amount / paid_at: the sum of verified payments. Customers
--    can't change them (the lifecycle trigger blocks every non-status change).
--  * Every order (cash or online) is still confirmed automatically 2 minutes
--    after it is placed; online orders can be paid any time before delivery.
--    (An earlier version of this file made unpaid online orders wait — running
--    this file again restores the 2-minute rule.)
-- =============================================================================

alter table public.orders add column if not exists paid_amount numeric(12,2) not null default 0;
alter table public.orders add column if not exists paid_at     timestamptz;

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

-- Order lifecycle: customers may cancel within 2 minutes of placing an order.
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
      -- Inventory manager / admin: forward-only transitions
      if not ((old.status, new.status) in (
                ('pending','confirmed'), ('confirmed','packed'),
                ('packed','out_for_delivery'), ('out_for_delivery','delivered'),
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

-- Auto-confirm every order 2 minutes after it is placed.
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

-- Live payment updates in the app.
do $$
begin
  alter publication supabase_realtime add table public.order_payments;
exception when others then null;
end $$;
