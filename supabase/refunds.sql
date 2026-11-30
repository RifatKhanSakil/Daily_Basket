-- =============================================================================
-- Daily Basket — refunds for cancelled orders that were paid online.
-- Run once in Supabase → SQL Editor (after online_payments.sql). Safe to run
-- again. Then redeploy the "sslcommerz" Edge Function.
--
--  * Cancelling an order (stock goes back automatically, as before) that has
--    online payments sets orders.refund_status = 'pending'.
--  * The app then calls the Edge Function's /refund route, which asks
--    SSLCommerz to refund each paid attempt and records the result:
--      processing → SSLCommerz accepted it and is sending the money back
--      refunded   → done
--      failed     → SSLCommerz refused (e.g. this server's IP isn't
--                   registered with SSLCommerz for refunds). Refund it from
--                   the SSLCommerz merchant panel, then tap "Mark refunded".
--  * mark_order_refunded(): inventory manager / admin records a refund made
--    by hand in the SSLCommerz panel.
-- =============================================================================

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
