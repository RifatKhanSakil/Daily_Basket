-- =============================================================================
-- Daily Basket — category tree + products sold per piece or by weight
-- Run this whole file once in Supabase → SQL Editor (safe to run again).
-- The structural parts are also included in schema.sql.
--
--  - categories.parent_id: Food → Fruits & Vegetables → Fresh Vegetables …
--  - products.unit_type 'piece' | 'weight'. Weight products: price is per kg,
--    stock_quantity is in GRAMS, pack_sizes_g lists the packs customers can
--    pick (e.g. {100,250,500,1000}). A customer buys N packs of one size.
--  - order_items.pack_grams: the pack size of a weight line (null = piece).
-- =============================================================================

-- 1. Category tree ------------------------------------------------------------
alter table public.categories
  add column if not exists parent_id uuid references public.categories(id) on delete restrict;
alter table public.categories
  add column if not exists sort_order integer not null default 0;
create index if not exists categories_parent_idx on public.categories(parent_id);

-- 2. Units --------------------------------------------------------------------
alter table public.products add column if not exists unit_type    text      not null default 'piece';
alter table public.products add column if not exists pack_sizes_g integer[] not null default '{}';
alter table public.products add column if not exists unit_label   text;

alter table public.products drop constraint if exists products_unit_type_check;
alter table public.products add constraint products_unit_type_check
  check (unit_type in ('piece','weight')) not valid;
alter table public.products drop constraint if exists products_pack_sizes_check;
alter table public.products add constraint products_pack_sizes_check
  check (unit_type = 'piece' or (cardinality(pack_sizes_g) > 0 and 0 < all (pack_sizes_g))) not valid;

alter table public.order_items add column if not exists pack_grams integer;
alter table public.order_items drop constraint if exists order_items_pack_grams_check;
alter table public.order_items add constraint order_items_pack_grams_check
  check (pack_grams is null or pack_grams > 0) not valid;

-- "250 gm", "1 kg", "1.5 kg"
create or replace function public.pack_label(p_grams integer)
returns text language sql immutable as $$
  select case
    when p_grams < 1000 then p_grams || ' gm'
    else rtrim(rtrim(to_char(p_grams / 1000.0, 'FM999990.000'), '0'), '.') || ' kg'
  end;
$$;
grant execute on function public.pack_label(integer) to anon, authenticated;

-- 3. Order lines: packs for weight products ------------------------------------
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

-- 4. Cancelling restores grams for weight lines ---------------------------------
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

-- 5. Category tree content (from the Shwapno-style menu) -------------------------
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
