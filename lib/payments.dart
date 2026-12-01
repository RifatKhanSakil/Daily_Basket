// lib/payments.dart
//
// Online payment (bKash / card / internet banking) through SSLCommerz.
// The app never sees the store keys: the "sslcommerz" Edge Function starts the
// payment, SSLCommerz shows its secure page here in a WebView, and the server
// checks the result with SSLCommerz before marking the order paid. The page
// finally goes to …/sslcommerz/done?status=…, where this screen closes.
// On the web (no WebView there) the page opens in a new browser tab and
// WebPaymentScreen waits for the server to record the attempt's result.

import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'common.dart';
import 'theme/app_theme.dart';

// kPaymentsTestMode (test payments and refunds) lives in common.dart.

enum PaymentOutcome { paid, failed, cancelled }

/// Maps the end page's `status` query to an outcome.
PaymentOutcome outcomeFromStatus(String? status) => switch (status) {
  'paid' => PaymentOutcome.paid,
  'cancelled' => PaymentOutcome.cancelled,
  _ => PaymentOutcome.failed,
};

/// True for the page the server sends the browser to when it's finished.
bool isPaymentDoneUrl(String url) =>
    url.contains('/functions/v1/sslcommerz/done');

/// Pays what is still due on [orderId]. Returns null if the payment page
/// could not be opened (the reason is shown as a toast).
Future<PaymentOutcome?> payOnline(BuildContext context, Object orderId) =>
    _payThroughGateway(
      context,
      body: {'order_id': orderId.toString()},
      refId: orderId,
    );

/// Pays a Daily Basket Monthly ration application with bKash. Same secure
/// page and outcomes as [payOnline].
Future<PaymentOutcome?> payRation(BuildContext context, Object rationId) =>
    _payThroughGateway(
      context,
      body: {'ration_id': rationId.toString()},
      refId: rationId,
      what: 'ration',
      table: 'ration_payments',
    );

Future<PaymentOutcome?> _payThroughGateway(
  BuildContext context, {
  required Map<String, dynamic> body,
  required Object refId,
  String what = 'order',
  String table = 'order_payments',
}) async {
  final orderId = refId; // used in log lines and the web check below
  // The Supabase client sends the signed-in user's JWT as the bearer token on
  // functions.invoke (refreshing it first if needed); without a session it
  // would send only the anon key and /init would answer 401.
  if (db.auth.currentSession == null) {
    _logPayment('init skipped for order $orderId: no signed-in session');
    if (context.mounted) {
      toast(context, 'Please sign in again to pay.', error: true);
    }
    return null;
  }
  String url;
  String? tranId;
  try {
    final res = await db.functions.invoke('sslcommerz/init', body: body);
    final data = res.data;
    final u = data is Map ? data['url'] : null;
    if (u is! String || u.isEmpty) {
      throw FormatException('init response has no url: $data');
    }
    url = u;
    tranId = (data as Map)['tran_id']?.toString();
    _logPayment('init ok for order $orderId (status ${res.status})');
  } on FunctionException catch (e, st) {
    final details = e.details;
    _logPayment(
      'init failed for order $orderId: HTTP ${e.status} '
      '${e.reasonPhrase ?? ''} $details',
      error: e,
      stackTrace: st,
    );
    final message = details is Map && details['error'] != null
        ? details['error'].toString()
        : 'Could not open the payment page. Please try again.';
    if (context.mounted) toast(context, message, error: true);
    return null;
  } catch (e, st) {
    _logPayment('init failed for order $orderId: $e', error: e, stackTrace: st);
    if (context.mounted) toast(context, errorText(e), error: true);
    return null;
  }
  if (!context.mounted) return null;
  // webview_flutter has no web implementation: in a browser the payment page
  // opens in a new tab and this tab waits for the server to record the result.
  final outcome = await Navigator.of(context).push<PaymentOutcome>(
    MaterialPageRoute(
      builder: (_) => kIsWeb
          ? WebPaymentScreen(
              url: url,
              orderId: orderId,
              tranId: tranId,
              table: table,
            )
          : PaymentScreen(url: url),
    ),
  );
  _logPayment('$what $orderId payment outcome: ${outcome?.name ?? 'closed'}');
  return outcome ?? PaymentOutcome.cancelled;
}

/// Payment diagnostics in the debug console / `flutter logs` (tag "payments").
/// Never logs tokens or the gateway session URL.
void _logPayment(String message, {Object? error, StackTrace? stackTrace}) {
  developer.log(
    message,
    name: 'payments',
    error: error,
    stackTrace: stackTrace,
    level: error == null ? 800 : 1000,
  );
  if (error != null) debugPrint('[payments] $message');
}

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.url});

  final String url;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final WebViewController _web;
  int _progress = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onNavigationRequest: (request) {
            if (isPaymentDoneUrl(request.url)) {
              _finish(request.url);
              return NavigationDecision.prevent;
            }
            // Only web pages; ignore app links (intent://, bkash:// …).
            final scheme = Uri.tryParse(request.url)?.scheme;
            return scheme == 'http' || scheme == 'https'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          // Redirects don't always reach onNavigationRequest.
          onPageStarted: (url) {
            if (isPaymentDoneUrl(url)) _finish(url);
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null && isPaymentDoneUrl(url)) _finish(url);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? true) {
              _logPayment(
                'payment page failed to load: ${e.errorCode} ${e.description}',
                error: e.errorType ?? 'web resource error',
              );
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  void _finish(String url) {
    if (_finished || !mounted) return;
    _finished = true;
    final status = Uri.tryParse(url)?.queryParameters['status'];
    _logPayment('done callback: status=$status');
    Navigator.of(context).pop(outcomeFromStatus(status));
  }

  Future<void> _leave() async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel the payment?',
      message:
          'Nothing is lost: your order or ration application is saved. You can '
          'pay later from its page.',
      action: 'Cancel payment',
      destructive: true,
    );
    if (ok && mounted && !_finished) {
      _finished = true;
      Navigator.of(context).pop(PaymentOutcome.cancelled);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _web.canGoBack()) {
          await _web.goBack();
        } else {
          await _leave();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          leading: IconButton(
            tooltip: 'Cancel payment',
            icon: const Icon(Icons.close_rounded),
            onPressed: _leave,
          ),
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 18),
              SizedBox(width: 6),
              Text('Secure payment'),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: _progress < 100
                ? LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress / 100,
                    minHeight: 3,
                  )
                : const SizedBox(height: 3),
          ),
        ),
        body: Column(
          children: [
            if (kPaymentsTestMode)
              Container(
                width: double.infinity,
                color: AppColors.mintLight,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screen,
                  vertical: 8,
                ),
                child: Text(
                  'Test mode — no real money is charged.',
                  textAlign: TextAlign.center,
                  style: AppText.meta.copyWith(color: AppColors.primary),
                ),
              ),
            Expanded(child: WebViewWidget(controller: _web)),
          ],
        ),
      ),
    );
  }
}

/// Web only: opens the SSLCommerz page in a new tab (on a tap, so the browser
/// doesn't block the pop-up) and checks every few seconds whether the server
/// has recorded this attempt as paid, failed or cancelled.
class WebPaymentScreen extends StatefulWidget {
  const WebPaymentScreen({
    super.key,
    required this.url,
    required this.orderId,
    this.tranId,
    this.table = 'order_payments',
  });

  final String url;
  final Object orderId;
  final String? tranId;

  /// Table holding this attempt: order_payments or ration_payments.
  final String table;

  @override
  State<WebPaymentScreen> createState() => _WebPaymentScreenState();
}

class _WebPaymentScreenState extends State<WebPaymentScreen> {
  Timer? _poll;
  bool _opened = false;
  bool _checking = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final ok = await launchUrl(
        Uri.parse(widget.url),
        webOnlyWindowName: '_blank',
      );
      if (!ok) throw StateError('the browser did not open the payment tab');
      if (mounted) setState(() => _opened = true);
    } catch (e, st) {
      _logPayment('could not open payment tab: $e', error: e, stackTrace: st);
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _check() async {
    if (_checking || _finished) return;
    _checking = true;
    try {
      PaymentOutcome? outcome;
      if (widget.tranId != null) {
        final row = await db
            .from(widget.table)
            .select('status')
            .eq('tran_id', widget.tranId!)
            .maybeSingle();
        outcome = switch (row?['status']) {
          'paid' => PaymentOutcome.paid,
          'failed' => PaymentOutcome.failed,
          'cancelled' => PaymentOutcome.cancelled,
          _ => null,
        };
      } else {
        final order = await db
            .from('orders')
            .select('payment_method, total_amount, paid_amount')
            .eq('id', widget.orderId)
            .maybeSingle();
        if (order != null && amountDue(order) <= 0) {
          outcome = PaymentOutcome.paid;
        }
      }
      if (outcome != null) _finish(outcome);
    } catch (e, st) {
      _logPayment('payment status check failed: $e', error: e, stackTrace: st);
    } finally {
      _checking = false;
    }
  }

  void _finish(PaymentOutcome outcome) {
    if (_finished || !mounted) return;
    _finished = true;
    _poll?.cancel();
    _logPayment('web payment result: ${outcome.name}');
    Navigator.of(context).pop(outcome);
  }

  Future<void> _leave() async {
    final ok = await confirmDialog(
      context,
      title: 'Stop waiting for the payment?',
      message:
          'If you already paid, it will still be recorded. Otherwise you can '
          'pay later from the order or ration page.',
      action: 'Stop waiting',
      destructive: true,
    );
    if (ok) _finish(PaymentOutcome.cancelled);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          leading: IconButton(
            tooltip: 'Cancel payment',
            icon: const Icon(Icons.close_rounded),
            onPressed: _leave,
          ),
          title: const Text('Secure payment'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.screen),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 40,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _opened
                        ? 'Finish paying in the new tab.\nThis page updates '
                              'by itself when the payment is done.'
                        : 'The secure SSLCommerz payment page opens in a '
                              'new tab.',
                    textAlign: TextAlign.center,
                    style: AppText.body,
                  ),
                  if (kPaymentsTestMode) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Test mode — no real money is charged.',
                      textAlign: TextAlign.center,
                      style: AppText.meta.copyWith(color: AppColors.primary),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (_opened) ...[
                    const LinearProgressIndicator(minHeight: 3),
                    const SizedBox(height: 16),
                  ],
                  FilledButton.icon(
                    onPressed: _open,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text(
                      _opened
                          ? 'Open the payment page again'
                          : 'Pay in a new tab',
                    ),
                  ),
                  if (_opened) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _check,
                      child: const Text('I’ve finished — check now'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// After cancelling an order paid online: asks the server to refund it
/// through SSLCommerz, or (called again) checks how the refund is going.
/// Shows the result as a toast and returns the server's summary
/// ({refund_status, refunded_amount, error}), or null if the call failed.
Future<Map<String, dynamic>?> requestRefund(
  BuildContext context,
  Object orderId, {
  bool isStaff = false,
}) async {
  try {
    final res = await db.functions.invoke(
      'sslcommerz/refund',
      body: {'order_id': orderId.toString()},
    );
    final r = Map<String, dynamic>.from(res.data as Map);
    _logPayment('refund for order $orderId: $r');
    if (!context.mounted) return r;
    final amount = taka(asDouble(r['refunded_amount']));
    switch (r['refund_status']) {
      case 'refunded' when r['test'] == true:
        toast(
          context,
          'Test refund of $amount recorded — no real money moved.',
        );
      case 'refunded':
        toast(context, 'Refunded $amount.');
      case 'processing':
        toast(
          context,
          'Refund started — SSLCommerz is sending the money back. It can '
          'take a few working days to arrive.',
        );
      case 'failed':
        toast(
          context,
          isStaff
              ? 'SSLCommerz could not refund automatically'
                    '${r['error'] == null ? '' : ' (${r['error']})'}. Refund '
                    'it from the SSLCommerz merchant panel, then tap '
                    '“Mark refunded”.'
              : 'Your refund is pending — the store will send it back soon.',
          error: isStaff,
        );
      default:
        toast(context, 'Refund pending.');
    }
    return r;
  } on FunctionException catch (e, st) {
    final details = e.details;
    _logPayment(
      'refund failed for order $orderId: HTTP ${e.status} $details',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) {
      toast(
        context,
        details is Map && details['error'] != null
            ? details['error'].toString()
            : 'Could not start the refund. Try “Check refund” again.',
        error: true,
      );
    }
  } catch (e, st) {
    _logPayment(
      'refund failed for order $orderId: $e',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) toast(context, errorText(e), error: true);
  }
  return null;
}
