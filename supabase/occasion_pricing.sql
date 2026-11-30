-- supabase/occasion_pricing.sql
--
-- Occasional discounts replace product discounts.
-- While an order has an occasional (flat) discount, every product is priced
-- at its regular price and only the occasion discount is taken off the
-- order. Product discounts apply only when no occasion is live.
--
-- Run once in the Supabase SQL Editor (also in schema.sql). Orders placed
-- earlier keep the prices they were placed with.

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

revoke all on function public._add_order_lines(uuid, jsonb, boolean) from public, anon, authenticated;
