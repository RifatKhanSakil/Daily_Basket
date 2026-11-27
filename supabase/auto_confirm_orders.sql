-- =============================================================================
-- Daily Basket — auto-confirm orders after 2 minutes
-- Run this whole file once in Supabase → SQL Editor (safe to run again).
-- The same changes are included in schema.sql.
--
-- Rules:
--  - A pending order that the inventory manager hasn't confirmed within
--    2 minutes is confirmed automatically.
--  - The customer can cancel only during those first 2 minutes.
-- =============================================================================

-- 1. Order lifecycle: trusted RPCs may change status; customers can cancel
--    only within 2 minutes of placing the order.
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

-- 2. Confirm every order that has been pending for 2 minutes or more.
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

-- 3. Run it every 15 seconds with pg_cron (every minute on older pg_cron).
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

-- Confirm anything already overdue right now.
select public.auto_confirm_pending_orders() as orders_confirmed_now;
