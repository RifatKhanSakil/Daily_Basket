// Daily Basket — online payments through SSLCommerz (bKash, cards, internet
// banking). Runs on Supabase Edge Functions; the store keys never reach the app.
//
// Secrets (Supabase → Edge Functions → Secrets):
//   SSLCZ_STORE_ID, SSLCZ_STORE_PASSWD   from SSLCommerz
//   SSLCZ_LIVE=true                      only when using a live (real money) store
//
// Routes (deployed with --no-verify-jwt; /init checks the user's token itself):
//   POST /init      { order_id }  → { url }   signed-in customer starts paying
//   POST /init      { ration_id } → { url }   same, for a Daily Basket Monthly
//                                             ration application (bKash)
//   POST /refund    { ration_id }             admin, after rejecting a ration
//   POST /success | /fail | /cancel           SSLCommerz sends the browser here
//                                             (a verified payment also confirms
//                                             a pending order straight away)
//   POST /ipn                                  SSLCommerz server notification
//   POST /refund    { order_id } → refund summary  staff (or the customer) after
//                                             cancelling a paid order; called
//                                             again to check progress
//   GET  /done?status=…                        end page; the app closes on it
//
// Privacy: SSLCommerz requires customer fields. We send only the customer's
// name and email, so the store can see who paid; phone and address are always
// placeholders.

import { createClient } from 'jsr:@supabase/supabase-js@2';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
// Projects with the new API keys get SUPABASE_SECRET_KEYS ({"default": "sb_secret_…"});
// older ones only the legacy service-role JWT.
function serverKey(): string {
  try {
    const keys = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}');
    const key = keys.default ?? Object.values(keys)[0];
    if (typeof key === 'string' && key) return key;
  } catch {
    // fall through
  }
  return Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
}
const SERVICE_KEY = serverKey();
// Trimmed: the dashboard's multi-line Value box easily keeps a stray newline.
const STORE_ID = (Deno.env.get('SSLCZ_STORE_ID') ?? '').trim();
const STORE_PASSWD = (Deno.env.get('SSLCZ_STORE_PASSWD') ?? '').trim();
const LIVE = Deno.env.get('SSLCZ_LIVE') === 'true';
const GATEWAY = LIVE
  ? 'https://securepay.sslcommerz.com'
  : 'https://sandbox-gw.sslcommerz.com'; // new sandbox (accounts made at sandbox-gw.sslcommerz.com/register)
const SELF = `${SUPABASE_URL}/functions/v1/sslcommerz`;

const admin = createClient(SUPABASE_URL, SERVICE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

const round2 = (n: number) => Math.round(n * 100) / 100;

/** Name for SSLCommerz: the one given at checkout, else the account's name. */
function customerName(
  checkoutName: string | null,
  user: { user_metadata?: Record<string, unknown> },
): string {
  const meta = user.user_metadata ?? {};
  const name = [checkoutName, meta.full_name, meta.name]
    .map((v) => (typeof v === 'string' ? v.trim() : ''))
    .find((v) => v.length > 0);
  return (name ?? 'Daily Basket Customer').slice(0, 50);
}

/** Which payment options the SSLCommerz page shows for each app choice. */
const GATEWAY_LIST: Record<string, string> = {
  bkash: 'bkash',
  bank: 'internetbank,visacard,mastercard,amexcard,othercard',
};

async function init(req: Request): Promise<Response> {
  if (!STORE_ID || !STORE_PASSWD) {
    return json({ error: 'Online payment is not set up yet.' }, 503);
  }
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: userData, error: userError } = await admin.auth.getUser(token);
  if (userError || !userData.user) {
    return json({ error: 'Please sign in again.' }, 401);
  }

  const body = await req.json().catch(() => ({}));
  if (typeof body.ration_id === 'string') {
    return await initRation(body.ration_id, userData.user);
  }
  const { order_id } = body;
  if (typeof order_id !== 'string') return json({ error: 'Missing order.' }, 400);

  const { data: order, error: orderError } = await admin
    .from('orders')
    .select(
      'id, customer_id, invoice_no, status, payment_method, total_amount, paid_amount, customer_name',
    )
    .eq('id', order_id)
    .maybeSingle();
  if (orderError) console.error('Order lookup failed', orderError.message);
  if (!order || order.customer_id !== userData.user.id) {
    return json({ error: 'Order not found.' }, 404);
  }
  if (order.status === 'cancelled' || order.status === 'delivered') {
    return json({ error: `This order is already ${order.status}.` }, 409);
  }
  if (!(order.payment_method in GATEWAY_LIST)) {
    return json({ error: 'This order is paid in cash on delivery.' }, 409);
  }
  const due = round2(Number(order.total_amount) - Number(order.paid_amount));
  if (due <= 0) return json({ error: 'This order is already paid.' }, 409);

  // A new attempt replaces any earlier one the customer left open (closed the
  // page without paying or cancelling; SSLCommerz shows those as UNKNOWN).
  // If an old page is still paid after all, /success and /ipn still record it.
  await admin
    .from('order_payments')
    .update({ status: 'cancelled', updated_at: new Date().toISOString() })
    .eq('order_id', order.id)
    .eq('status', 'initiated');

  // Unique per attempt, at most 30 characters.
  const tranId = `DB${order.invoice_no}-${Date.now().toString(36)}`.slice(0, 30);
  const { error: insertError } = await admin.from('order_payments').insert({
    order_id: order.id,
    tran_id: tranId,
    amount: due,
    method: order.payment_method,
  });
  if (insertError) return json({ error: 'Could not start the payment.' }, 500);

  const form = new URLSearchParams({
    store_id: STORE_ID,
    store_passwd: STORE_PASSWD,
    total_amount: due.toFixed(2),
    currency: 'BDT',
    tran_id: tranId,
    success_url: `${SELF}/success`,
    fail_url: `${SELF}/fail`,
    cancel_url: `${SELF}/cancel`,
    ipn_url: `${SELF}/ipn`,
    multi_card_name: GATEWAY_LIST[order.payment_method],
    // Name and email identify who paid; the rest are placeholders (see "Privacy").
    cus_name: customerName(order.customer_name, userData.user),
    cus_email: userData.user.email || 'customer@example.com',
    cus_add1: 'Dhaka',
    cus_city: 'Dhaka',
    cus_postcode: '1000',
    cus_country: 'Bangladesh',
    cus_phone: '01700000000',
    shipping_method: 'NO',
    num_of_item: '1',
    product_name: `Daily Basket order ${order.invoice_no}`,
    product_category: 'Groceries',
    product_profile: 'general',
    value_a: order.id,
  });

  const res = await fetch(`${GATEWAY}/gwprocess/v4/api.php`, {
    method: 'POST',
    body: form,
  });
  const session = await res.json().catch(() => null);
  if (!session || session.status !== 'SUCCESS' || !session.GatewayPageURL) {
    await admin.from('order_payments').update({ status: 'failed' }).eq('tran_id', tranId);
    console.error('SSLCommerz session failed', session?.failedreason ?? res.status);
    return json(
      { error: `Payment gateway error: ${session?.failedreason ?? 'please try again'}` },
      502,
    );
  }
  return json({ url: session.GatewayPageURL, tran_id: tranId, amount: due });
}

// ── Monthly ration payments ────────────────────────────────────────────────────
// Same flow as orders, but recorded in ration_payments / ration_subscriptions
// (supabase/ration.sql). Ration payments are always bKash. Their tran_ids start
// with "DBR"; order payments are "DB<invoice number>-…", so the two never clash.

async function initRation(
  rationId: string,
  user: { id: string; email?: string | null; user_metadata?: Record<string, unknown> },
): Promise<Response> {
  const userId = user.id;
  const { data: sub, error } = await admin
    .from('ration_subscriptions')
    .select('id, customer_id, status, total_amount, paid_amount, customer_name')
    .eq('id', rationId)
    .maybeSingle();
  if (error) console.error('Ration lookup failed', error.message);
  if (!sub || sub.customer_id !== userId) {
    return json({ error: 'Monthly ration application not found.' }, 404);
  }
  if (sub.status !== 'awaiting_payment') {
    return json({ error: 'This application does not need a payment.' }, 409);
  }
  const due = round2(Number(sub.total_amount) - Number(sub.paid_amount));
  if (due <= 0) return json({ error: 'This application is already paid.' }, 409);

  await admin
    .from('ration_payments')
    .update({ status: 'cancelled', updated_at: new Date().toISOString() })
    .eq('ration_id', sub.id)
    .eq('status', 'initiated');

  const tranId = `DBR${sub.id.slice(0, 8)}-${Date.now().toString(36)}`.slice(0, 30);
  const { error: insertError } = await admin.from('ration_payments').insert({
    ration_id: sub.id,
    tran_id: tranId,
    amount: due,
    method: 'bkash',
  });
  if (insertError) return json({ error: 'Could not start the payment.' }, 500);

  const form = new URLSearchParams({
    store_id: STORE_ID,
    store_passwd: STORE_PASSWD,
    total_amount: due.toFixed(2),
    currency: 'BDT',
    tran_id: tranId,
    success_url: `${SELF}/success`,
    fail_url: `${SELF}/fail`,
    cancel_url: `${SELF}/cancel`,
    ipn_url: `${SELF}/ipn`,
    multi_card_name: GATEWAY_LIST.bkash,
    cus_name: customerName(sub.customer_name, user),
    cus_email: user.email || 'customer@example.com',
    cus_add1: 'Dhaka',
    cus_city: 'Dhaka',
    cus_postcode: '1000',
    cus_country: 'Bangladesh',
    cus_phone: '01700000000',
    shipping_method: 'NO',
    num_of_item: '1',
    product_name: 'Daily Basket Monthly ration',
    product_category: 'Groceries',
    product_profile: 'general',
    value_a: sub.id,
  });
  const res = await fetch(`${GATEWAY}/gwprocess/v4/api.php`, { method: 'POST', body: form });
  const session = await res.json().catch(() => null);
  if (!session || session.status !== 'SUCCESS' || !session.GatewayPageURL) {
    await admin.from('ration_payments').update({ status: 'failed' }).eq('tran_id', tranId);
    console.error('SSLCommerz ration session failed', session?.failedreason ?? res.status);
    return json(
      { error: `Payment gateway error: ${session?.failedreason ?? 'please try again'}` },
      502,
    );
  }
  return json({ url: session.GatewayPageURL, tran_id: tranId, amount: due });
}

const isRationTran = (tranId: string) => tranId.startsWith('DBR');

/** Records a verified ration payment once, then moves the ration to "waiting for approval". */
async function confirmRationPayment(tranId: string, valId: string): Promise<boolean> {
  const { data: payment } = await admin
    .from('ration_payments')
    .select('id, ration_id, amount, status')
    .eq('tran_id', tranId)
    .maybeSingle();
  if (!payment) return false;
  if (payment.status === 'paid') return true;

  const v = await validate(valId);
  const ok =
    v &&
    (v.status === 'VALID' || v.status === 'VALIDATED') &&
    v.tran_id === tranId &&
    v.value_a === payment.ration_id &&
    (v.currency_type ?? 'BDT') === 'BDT' &&
    Math.abs(Number(v.currency_amount ?? v.amount) - Number(payment.amount)) < 0.01;
  if (!ok) {
    console.error('Ration payment validation failed', tranId, v?.status);
    return false;
  }

  const { data: updated } = await admin
    .from('ration_payments')
    .update({
      status: 'paid',
      val_id: valId,
      card_type: v.card_type ?? null,
      bank_tran_id: v.bank_tran_id ?? null,
      updated_at: new Date().toISOString(),
    })
    .eq('id', payment.id)
    .neq('status', 'paid')
    .select('id');
  if (updated && updated.length > 0) {
    const { data: rows } = await admin
      .from('ration_payments')
      .select('amount')
      .eq('ration_id', payment.ration_id)
      .eq('status', 'paid');
    const total = round2((rows ?? []).reduce((a, r) => a + Number(r.amount), 0));
    await admin
      .from('ration_subscriptions')
      .update({ paid_amount: total, paid_at: new Date().toISOString(), updated_at: new Date().toISOString() })
      .eq('id', payment.ration_id);
    // Paid → now waits for the Admin. (Paid after being rejected/cancelled: refund it.)
    await admin
      .from('ration_subscriptions')
      .update({ status: 'pending_approval' })
      .eq('id', payment.ration_id)
      .eq('status', 'awaiting_payment');
    const { data: s } = await admin
      .from('ration_subscriptions')
      .select('status')
      .eq('id', payment.ration_id)
      .maybeSingle();
    if (s?.status === 'rejected' || s?.status === 'cancelled') {
      await admin
        .from('ration_payments')
        .update({ refund_status: 'pending' })
        .eq('id', payment.id)
        .is('refund_status', null);
      await admin
        .from('ration_subscriptions')
        .update({ refund_status: 'pending' })
        .eq('id', payment.ration_id);
    }
  }
  return true;
}

/** Refunds a rejected ration (admin only); call again to check progress. */
async function refundRation(req: Request, rationId: string): Promise<Response> {
  const user = await signedInUser(req);
  if (!user) return json({ error: 'Please sign in again.' }, 401);
  const { data: profile } = await admin
    .from('profiles')
    .select('role')
    .eq('id', user.id)
    .maybeSingle();
  if (profile?.role !== 'admin') return json({ error: 'Only an admin can refund.' }, 403);

  const { data: sub } = await admin
    .from('ration_subscriptions')
    .select('id, status')
    .eq('id', rationId)
    .maybeSingle();
  if (!sub) return json({ error: 'Application not found.' }, 404);
  if (sub.status !== 'rejected' && sub.status !== 'cancelled') {
    return json({ error: 'Only rejected applications are refunded.' }, 409);
  }

  const { data: payments } = await admin
    .from('ration_payments')
    .select('id, tran_id, amount, val_id, bank_tran_id, refund_status, refund_trans_id, refund_ref_id')
    .eq('ration_id', sub.id)
    .eq('status', 'paid');
  for (const p of (payments ?? []) as PaymentRow[]) {
    if (p.refund_status === 'refunded') continue;
    try {
      await refundPayment(p, 'Daily Basket Monthly ration rejected', 'ration_payments');
    } catch (e) {
      console.error('Ration refund failed', p.tran_id, e);
      await setRefund(
        p.id,
        { refund_status: 'failed', refund_error: String(e).slice(0, 255) },
        'ration_payments',
      );
    }
  }

  const { data: rows } = await admin
    .from('ration_payments')
    .select('amount, refund_status, refund_error')
    .eq('ration_id', sub.id)
    .eq('status', 'paid');
  const list = rows ?? [];
  const refunded = round2(
    list.filter((r) => r.refund_status === 'refunded').reduce((a, r) => a + Number(r.amount), 0),
  );
  const status =
    list.length > 0 && list.every((r) => r.refund_status === 'refunded')
      ? 'refunded'
      : list.some((r) => r.refund_status === 'failed')
        ? 'failed'
        : list.some((r) => r.refund_status === 'processing')
          ? 'processing'
          : 'pending';
  await admin
    .from('ration_subscriptions')
    .update({
      refund_status: status,
      refunded_amount: refunded,
      updated_at: new Date().toISOString(),
      ...(status === 'refunded' ? { refunded_at: new Date().toISOString() } : {}),
    })
    .eq('id', sub.id);
  const error = list.find((r) => r.refund_error)?.refund_error ?? null;
  return json({ refund_status: status, refunded_amount: refunded, error, test: !LIVE });
}

/** Asks SSLCommerz whether [valId] is a real, completed payment. */
async function validate(valId: string) {
  const q = new URLSearchParams({
    val_id: valId,
    store_id: STORE_ID,
    store_passwd: STORE_PASSWD,
    v: '1',
    format: 'json',
  });
  const res = await fetch(`${GATEWAY}/validator/api/validationserverAPI.php?${q}`);
  return await res.json().catch(() => null);
}

/** Records a verified payment once (success page and IPN may both arrive). */
async function confirmPayment(tranId: string, valId: string): Promise<boolean> {
  if (isRationTran(tranId)) return await confirmRationPayment(tranId, valId);
  const { data: payment } = await admin
    .from('order_payments')
    .select('id, order_id, amount, status')
    .eq('tran_id', tranId)
    .maybeSingle();
  if (!payment) return false;
  if (payment.status === 'paid') return true;

  const v = await validate(valId);
  const ok =
    v &&
    (v.status === 'VALID' || v.status === 'VALIDATED') &&
    v.tran_id === tranId &&
    v.value_a === payment.order_id &&
    (v.currency_type ?? 'BDT') === 'BDT' &&
    Math.abs(Number(v.currency_amount ?? v.amount) - Number(payment.amount)) < 0.01;
  if (!ok) {
    console.error('Payment validation failed', tranId, v?.status);
    return false;
  }

  const { data: updated } = await admin
    .from('order_payments')
    .update({
      status: 'paid',
      val_id: valId,
      card_type: v.card_type ?? null,
      bank_tran_id: v.bank_tran_id ?? null, // needed for refunds
      updated_at: new Date().toISOString(),
    })
    .eq('id', payment.id)
    .neq('status', 'paid')
    .select('id');
  if (updated && updated.length > 0) await refreshPaidAmount(payment.order_id);
  return true;
}

async function refreshPaidAmount(orderId: string) {
  const { data: rows } = await admin
    .from('order_payments')
    .select('amount')
    .eq('order_id', orderId)
    .eq('status', 'paid');
  const total = round2((rows ?? []).reduce((a, r) => a + Number(r.amount), 0));
  await admin
    .from('orders')
    .update({ paid_amount: total, paid_at: new Date().toISOString() })
    .eq('id', orderId);
  // Paid after the order was cancelled (an old payment page): refund it too.
  const { data: o } = await admin
    .from('orders')
    .select('status')
    .eq('id', orderId)
    .maybeSingle();
  if (o?.status === 'cancelled') {
    await admin
      .from('order_payments')
      .update({ refund_status: 'pending' })
      .eq('order_id', orderId)
      .eq('status', 'paid')
      .is('refund_status', null);
    await admin.from('orders').update({ refund_status: 'pending' }).eq('id', orderId);
  }
  // A paid order doesn't wait for the 2-minute auto-confirm.
  await admin
    .from('orders')
    .update({ status: 'confirmed' })
    .eq('id', orderId)
    .eq('status', 'pending');
}

// ── Refunds ───────────────────────────────────────────────────────────────────
// Test mode (sandbox, SSLCZ_LIVE not "true"): refunds are simulated — marked
// refunded at once, nothing is sent to SSLCommerz.
// Live: the SSLCommerz Refund API. It needs the server's public IP
// registered with SSLCommerz; when it refuses,
// the payment is marked failed and the store refunds it from the merchant
// panel, then taps "Mark refunded" in the app (mark_order_refunded).

const REFUND_API = `${GATEWAY}/validator/api/merchantTransIDvalidationAPI.php`;

type PaymentRow = {
  id: string;
  tran_id: string;
  amount: number;
  val_id: string | null;
  bank_tran_id: string | null;
  refund_status: string | null;
  refund_trans_id: string | null;
  refund_ref_id: string | null;
};

async function signedInUser(req: Request) {
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data, error } = await admin.auth.getUser(token);
  return error ? null : data.user;
}

async function refund(req: Request): Promise<Response> {
  if (!STORE_ID || !STORE_PASSWD) {
    return json({ error: 'Online payment is not set up yet.' }, 503);
  }
  const user = await signedInUser(req);
  if (!user) return json({ error: 'Please sign in again.' }, 401);

  const body = await req.json().catch(() => ({}));
  if (typeof body.ration_id === 'string') return await refundRation(req, body.ration_id);
  const { order_id } = body;
  if (typeof order_id !== 'string') return json({ error: 'Missing order.' }, 400);

  const { data: order } = await admin
    .from('orders')
    .select('id, customer_id, invoice_no, status')
    .eq('id', order_id)
    .maybeSingle();
  const { data: profile } = await admin
    .from('profiles')
    .select('role')
    .eq('id', user.id)
    .maybeSingle();
  const staff = profile?.role === 'admin' || profile?.role === 'inventory_manager';
  if (!order || (!staff && order.customer_id !== user.id)) {
    return json({ error: 'Order not found.' }, 404);
  }
  if (order.status !== 'cancelled') {
    return json({ error: 'Only cancelled orders are refunded.' }, 409);
  }

  const { data: payments } = await admin
    .from('order_payments')
    .select(
      'id, tran_id, amount, val_id, bank_tran_id, refund_status, refund_trans_id, refund_ref_id',
    )
    .eq('order_id', order.id)
    .eq('status', 'paid');
  for (const p of (payments ?? []) as PaymentRow[]) {
    if (p.refund_status === 'refunded') continue;
    try {
      await refundPayment(p, `Daily Basket order ${order.invoice_no} cancelled`);
    } catch (e) {
      console.error('Refund failed', p.tran_id, e);
      await setRefund(p.id, { refund_status: 'failed', refund_error: String(e).slice(0, 255) });
    }
  }
  return json(await refreshRefundStatus(order.id));
}

async function setRefund(
  paymentId: string,
  fields: Record<string, unknown>,
  table: 'order_payments' | 'ration_payments' = 'order_payments',
) {
  await admin
    .from(table)
    .update({ ...fields, updated_at: new Date().toISOString() })
    .eq('id', paymentId);
}

/** Starts the refund of one paid attempt, or checks one already started. */
async function refundPayment(
  p: PaymentRow,
  remark: string,
  table: 'order_payments' | 'ration_payments' = 'order_payments',
) {
  // Test mode (sandbox store): simulate the refund. SSLCommerz is not
  // contacted and no money moves; the order just shows as refunded.
  if (!LIVE) {
    await setRefund(p.id, {
      refund_status: 'refunded',
      refund_trans_id: p.refund_trans_id ?? `R${p.tran_id}`.slice(0, 30),
      refund_ref_id: `TEST-${p.tran_id}`.slice(0, 50),
      refunded_at: new Date().toISOString(),
      refund_error: null,
    }, table);
    return;
  }

  if (p.refund_ref_id) {
    const q = new URLSearchParams({
      refund_ref_id: p.refund_ref_id,
      store_id: STORE_ID,
      store_passwd: STORE_PASSWD,
      format: 'json',
    });
    const res = await fetch(`${REFUND_API}?${q}`);
    const r = await res.json().catch(() => null);
    if (r?.APIConnect !== 'DONE') {
      await setRefund(p.id, {
        refund_error: `Refund check: ${r?.errorReason || r?.APIConnect || `HTTP ${res.status}`}`,
      }, table);
      return;
    }
    if (r.status === 'refunded') {
      await setRefund(p.id, {
        refund_status: 'refunded',
        refunded_at: new Date().toISOString(),
        refund_error: null,
      }, table);
    } else if (r.status === 'cancelled') {
      await setRefund(p.id, {
        refund_status: 'failed',
        refund_error: r.errorReason || 'SSLCommerz cancelled the refund',
      }, table);
    } else {
      await setRefund(p.id, { refund_status: 'processing', refund_error: null }, table);
    }
    return;
  }

  // The bank transaction id comes from SSLCommerz's validation of the payment.
  let bankTranId = p.bank_tran_id;
  if (!bankTranId && p.val_id) {
    bankTranId = (await validate(p.val_id))?.bank_tran_id ?? null;
    if (bankTranId) await setRefund(p.id, { bank_tran_id: bankTranId }, table);
  }
  if (!bankTranId) {
    await setRefund(p.id, {
      refund_status: 'failed',
      refund_error: 'SSLCommerz did not return the bank transaction id',
    }, table);
    return;
  }

  // Same id on every retry, so SSLCommerz never refunds an attempt twice.
  const refundTransId = p.refund_trans_id ?? `R${p.tran_id}`.slice(0, 30);
  const q = new URLSearchParams({
    bank_tran_id: bankTranId,
    refund_trans_id: refundTransId,
    refund_amount: Number(p.amount).toFixed(2),
    refund_remarks: remark,
    refe_id: p.tran_id,
    store_id: STORE_ID,
    store_passwd: STORE_PASSWD,
    v: '1',
    format: 'json',
  });
  const res = await fetch(`${REFUND_API}?${q}`);
  const r = await res.json().catch(() => null);
  if (r?.APIConnect === 'DONE' && (r.status === 'success' || r.status === 'processing')) {
    await setRefund(p.id, {
      refund_status: 'processing',
      refund_trans_id: refundTransId,
      refund_ref_id: r.refund_ref_id ?? null,
      refund_error: null,
    }, table);
  } else {
    console.error('SSLCommerz refund refused', p.tran_id, r ?? res.status);
    await setRefund(p.id, {
      refund_status: 'failed',
      refund_trans_id: refundTransId,
      refund_error: String(
        r?.errorReason || r?.APIConnect || `SSLCommerz answered HTTP ${res.status}`,
      ).slice(0, 255),
    }, table);
  }
}

/** Sums the order's refund from its paid attempts and saves it on the order. */
async function refreshRefundStatus(orderId: string) {
  const { data: rows } = await admin
    .from('order_payments')
    .select('amount, refund_status, refund_error')
    .eq('order_id', orderId)
    .eq('status', 'paid');
  const list = rows ?? [];
  const refunded = round2(
    list
      .filter((r) => r.refund_status === 'refunded')
      .reduce((a, r) => a + Number(r.amount), 0),
  );
  const status =
    list.length > 0 && list.every((r) => r.refund_status === 'refunded')
      ? 'refunded'
      : list.some((r) => r.refund_status === 'failed')
        ? 'failed'
        : list.some((r) => r.refund_status === 'processing')
          ? 'processing'
          : 'pending';
  await admin
    .from('orders')
    .update({
      refund_status: status,
      refunded_amount: refunded,
      ...(status === 'refunded' ? { refunded_at: new Date().toISOString() } : {}),
    })
    .eq('id', orderId);
  const error = list.find((r) => r.refund_error)?.refund_error ?? null;
  return { refund_status: status, refunded_amount: refunded, error, test: !LIVE };
}

async function markUnpaid(tranId: string, status: 'failed' | 'cancelled') {
  if (!tranId) return;
  await admin
    .from(isRationTran(tranId) ? 'ration_payments' : 'order_payments')
    .update({ status, updated_at: new Date().toISOString() })
    .eq('tran_id', tranId)
    .eq('status', 'initiated');
}

async function formOf(req: Request): Promise<Record<string, string>> {
  try {
    const f = await req.formData();
    const out: Record<string, string> = {};
    f.forEach((v, k) => (out[k] = v.toString()));
    return out;
  } catch {
    return {};
  }
}

const done = (status: string, orderId = '') =>
  new Response(null, {
    status: 303,
    headers: {
      Location: `${SELF}/done?status=${status}&order=${encodeURIComponent(orderId)}`,
    },
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const route = new URL(req.url).pathname.split('/').filter(Boolean).pop();

  try {
    switch (route) {
      case 'init':
        return await init(req);
      case 'refund':
        return await refund(req);
      case 'success': {
        const f = await formOf(req);
        const paid = await confirmPayment(f.tran_id ?? '', f.val_id ?? '');
        return done(paid ? 'paid' : 'failed', f.value_a);
      }
      case 'fail': {
        const f = await formOf(req);
        await markUnpaid(f.tran_id ?? '', 'failed');
        return done('failed', f.value_a);
      }
      case 'cancel': {
        const f = await formOf(req);
        await markUnpaid(f.tran_id ?? '', 'cancelled');
        return done('cancelled', f.value_a);
      }
      case 'ipn': {
        const f = await formOf(req);
        if (f.status === 'VALID' && f.val_id) {
          await confirmPayment(f.tran_id ?? '', f.val_id);
        } else if (f.tran_id) {
          await markUnpaid(f.tran_id, f.status === 'CANCELLED' ? 'cancelled' : 'failed');
        }
        return new Response('ok');
      }
      case 'done':
        return new Response('You can go back to the Daily Basket app now.', {
          headers: { 'Content-Type': 'text/plain; charset=utf-8' },
        });
      default:
        return json({ error: 'Not found' }, 404);
    }
  } catch (e) {
    console.error(e);
    return json({ error: 'Something went wrong. Please try again.' }, 500);
  }
});
