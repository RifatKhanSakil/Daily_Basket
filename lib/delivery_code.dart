// lib/delivery_code.dart
//
// Delivery confirmation code (supabase/delivery_otp.sql). When the store
// dispatches an order the database creates a 4-digit code that only the
// customer can see (DeliveryCodeCard). At the door the customer tells it to
// the delivery person, who enters it (showDeliveryCodeDialog); a correct code
// marks the order delivered for everyone at once.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common.dart';
import 'theme/app_theme.dart';

/// Asks for the customer's code and confirms the delivery. Returns true when
/// the order is now delivered. [order] needs id, invoice_no, payment_method,
/// total_amount and paid_amount.
Future<bool> showDeliveryCodeDialog(BuildContext context, RowMap order) async {
  final delivered = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeliveryCodeDialog(order: order),
  );
  if (delivered == true && context.mounted) {
    toast(context, '${invoiceNumber(order)} delivered');
  }
  return delivered == true;
}

class _DeliveryCodeDialog extends StatefulWidget {
  const _DeliveryCodeDialog({required this.order});

  final RowMap order;

  @override
  State<_DeliveryCodeDialog> createState() => _DeliveryCodeDialogState();
}

class _DeliveryCodeDialogState extends State<_DeliveryCodeDialog> {
  final _code = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.length != 4) {
      setState(() => _error = 'Enter the 4-digit code.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = Map<String, dynamic>.from(
        await db.rpc(
              'confirm_delivery',
              params: {'p_order_id': widget.order['id'], 'p_code': code},
            )
            as Map,
      );
      if (!mounted) return;
      if (res['ok'] == true) {
        Navigator.of(context).pop(true);
        return;
      }
      final left = asInt(res['attempts_left']);
      setState(() {
        _submitting = false;
        _code.clear();
        _error = [
          (res['error'] ?? 'Wrong code.').toString(),
          if (left > 0 && left < 5) '$left tr${left == 1 ? 'y' : 'ies'} left.',
        ].join(' ');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final collect = amountToCollect(widget.order);
    return AlertDialog(
      title: Text('Deliver ${invoiceNumber(widget.order)}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: collect > 0
                  ? const Color(0xFFFFF3E0)
                  : AppColors.mintLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              collect > 0
                  ? 'Collect ${taka(collect)} in cash first.'
                  : 'Already paid online — nothing to collect.',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Ask the customer for the 4-digit delivery code shown in their '
            'app, and enter it here.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            enabled: !_submitting,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontSize: 28,
              letterSpacing: 12,
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••',
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Confirm delivery'),
        ),
      ],
    );
  }
}

/// Customer only: the code to tell the delivery person, shown while the
/// order is out for delivery. Appears the moment the store dispatches.
class DeliveryCodeCard extends StatefulWidget {
  const DeliveryCodeCard({super.key, required this.orderId});

  final Object orderId;

  @override
  State<DeliveryCodeCard> createState() => _DeliveryCodeCardState();
}

class _DeliveryCodeCardState extends State<DeliveryCodeCard> {
  String? _code;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _load();
    _unsubscribe = listenToTables(
      'delivery-code-${widget.orderId}',
      ['order_delivery_codes'],
      _load,
      filterColumn: 'order_id',
      filterValue: widget.orderId,
    );
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await db
          .from('order_delivery_codes')
          .select('code')
          .eq('order_id', widget.orderId)
          .maybeSingle();
      if (mounted) setState(() => _code = row?['code']?.toString());
    } catch (_) {
      // The card simply stays hidden; the order page shows its own errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    if (code == null) return const SizedBox.shrink();
    return Card(
      elevation: 0,
      color: AppColors.mintLight,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              'Your delivery code',
              style: AppText.meta.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: 6),
            SelectableText(
              code,
              style: const TextStyle(
                fontSize: 34,
                letterSpacing: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tell this code to the delivery person only after you have '
              'received your order.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
