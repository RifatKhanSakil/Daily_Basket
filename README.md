# Daily Basket — *Fresh Choices, Happy Living*

Flutter + Supabase grocery delivery app with three roles: **Customer**,
**Inventory Manager** and **Admin**.

## 1. Set up the backend (one time)

1. Open the Supabase dashboard → **SQL Editor** → New query.
2. Paste the whole of [`supabase/schema.sql`](supabase/schema.sql) and **Run**.
   It is idempotent and upgrades the earlier draft tables in place
   (`stock_qty` → `stock_quantity`, `discount_price` → `discount_percent`).
   On an empty store it also seeds a demo catalogue.
3. (Optional, for quick testing) **Authentication → Providers → Email**:
   turn off *Confirm email* so new sign-ups can log in immediately.
4. Create staff accounts: sign up in the app, then run in the SQL editor:

   ```sql
   update public.profiles set role = 'admin'
    where id = (select id from auth.users where email = 'you@example.com');
   update public.profiles set role = 'inventory_manager'
    where id = (select id from auth.users where email = 'manager@example.com');
   ```

## 2. Run the app

```bash
flutter pub get
flutter emulators --launch DailyBasket_Pixel   # Android emulator
flutter run
```

`flutter run -d windows` or `-d chrome` also work for quick testing.

## What's where

| File | Purpose |
|---|---|
| `supabase/schema.sql` | Tables, CHECK constraints, RLS, RPCs (`place_order`, `add_items_to_order`, `cancel_order`, `get_weekly_revenue_comparison`), triggers (`trg_restore_stock_on_order_cancel`, `trg_enforce_order_lifecycle`, `trg_guard_order_items_insert`), storage bucket, realtime |
| `lib/main.dart` | Supabase init, auth gate (guests can browse), role routing, sign in / sign up |
| `lib/customer_storefront.dart` | Browse/search, basket, checkout (bKash / Bank / COD), My Orders, add-to-order mode |
| `lib/order_details_page.dart` | Order timeline, items, bill; cancel / add products / confirm / pack / dispatch / invoice |
| `lib/staff_orders_view.dart` | Order queue for inventory managers and admins |
| `lib/inventory_manager_dashboard.dart` | Products (images, stock, Out of Stock), categories, orders |
| `lib/admin_dashboard.dart` | Revenue overview + weekly chart + week-over-week change, all orders, discounts |
| `lib/invoice_pdf.dart` | Branded PDF invoice (logo top-left, large "Daily Basket" title) |
| `lib/common.dart` | Pricing rules, statuses, formatting, shared widgets |

## Business rules (enforced in the database)

* **Phone**: digits only, max 11 (`^[0-9]{1,11}$`).
* **Pricing**: product % discount → occasional flat % discount (locked in when
  the order is placed) → delivery **80 BDT**, or **free when the discounted
  amount is over 1,999 BDT**.
* **Stock** is deducted atomically (row locks) when an order is placed or items
  are added; it is restored when an order is cancelled.
* **Lifecycle**: `pending → confirmed → packed → out_for_delivery → delivered`.
  Customers can cancel only while *pending*, and add products only until
  *packed*. Every addition recalculates the bill.
* **Invoices** can be downloaded by every role from *confirmed* onwards.
* **Revenue analytics** count confirmed, packed, dispatched and delivered
  orders, bucketed by Dhaka-time week (Mon–Sun).
* Only **admins** can set product discounts, occasional discounts or roles.
