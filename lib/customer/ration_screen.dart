// lib/customer/ration_screen.dart
//
// "Daily Basket Monthly": the customer's monthly ration. Depending on where
// the application is it shows an intro + Apply button, the payment to
// finish, "waiting for approval", or — once the Admin approved — the items,
// the amount paid and the subscription duration (start, end, days left).
// Shown as the Monthly tab once approved, and pushed from Home before that.

import 'package:flutter/material.dart';

import '../common.dart';
import '../payments.dart';
import '../ration.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'ration_apply_screen.dart';
import 'ration_dashboard.dart';
import 'store_controller.dart';

class RationScreen extends StatefulWidget {
  const RationScreen({super.key, this.onBack});

  /// Set when shown as a tab (back goes Home); null when pushed on top.
  final VoidCallback? onBack;

  @override
  State<RationScreen> createState() => _RationScreenState();
}

class _RationScreenState extends State<RationScreen> {
  bool _busy = false;

  Future<void> _apply() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RationApplyScreen()));
    await store.load(silent: true);
  }

  Future<void> _pay(RowMap sub) async {
    if (_busy) return;
    setState(() => _busy = true);
    final outcome = await payRation(context, sub['id']);
    await store.load(silent: true);
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == PaymentOutcome.paid) {
      toast(context, 'Payment received. Waiting for the Admin\'s approval.');
    } else if (outcome == PaymentOutcome.failed) {
      toast(context, 'The payment did not go through.', error: true);
    }
  }

  Future<void> _cancel(RowMap sub) async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel this application?',
      message: 'Nothing has been charged. You can apply again any time.',
      action: 'Cancel application',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await db.rpc('cancel_ration_application', params: {'p_id': sub['id']});
      await store.load(silent: true);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Daily Basket Monthly'),
        leading: widget.onBack == null
            ? null
            : BackButton(onPressed: widget.onBack),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final sub = store.ration;
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => store.load(silent: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.screen),
              children: [
                if (sub == null)
                  ..._intro()
                else
                  ..._forSubscription(sub, rationStatusOf(sub)),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── No ration yet ──────────────────────────────────────────────────────────

  List<Widget> _intro() => [
    const _RationBadge(),
    const SizedBox(height: 12),
    Text('Your monthly ration, sorted.', style: AppText.screenTitle),
    const SizedBox(height: 8),
    Text(
      'Choose what your family needs every month — milk, edible oil, salt, '
      'sugar, onion, garlic, vegetables, meat and fish — and pay once at the '
      'start of the month with bKash. After the Admin approves it, your '
      'ration is yours for a month.',
      style: AppText.body.copyWith(color: AppColors.textSecondary, height: 1.4),
    ),
    const SizedBox(height: 16),
    const _Bullet(Icons.edit_note_rounded, 'Fill in your monthly needs'),
    const _Bullet(Icons.payments_outlined, 'Pay the month up front with bKash'),
    const _Bullet(
      Icons.verified_outlined,
      'Admin approves — your month starts',
    ),
    const _Bullet(Icons.undo_rounded, 'Not approved? You are refunded'),
    const SizedBox(height: 20),
    PrimaryButton(
      label: 'Apply for monthly ration',
      icon: Icons.arrow_forward_rounded,
      onPressed: _apply,
    ),
  ];

  // ── Existing ration ────────────────────────────────────────────────────────

  List<Widget> _forSubscription(RowMap sub, String status) {
    final total = asDouble(sub['total_amount']);
    final paid = asDouble(sub['paid_amount']);
    final canApplyAgain = const {
      'expired',
      'rejected',
      'cancelled',
    }.contains(status);

    return [
      _StatusCard(status: status, sub: sub),
      const SizedBox(height: 14),
      if (status == 'active') ...[
        _DurationCard(sub: sub),
        const SizedBox(height: 14),
      ],
      if (status == 'active')
        RationDashboard(sub: sub)
      else
        _ItemsCard(sub: sub),
      const SizedBox(height: 14),
      if (asDouble(sub['discount_percent']) > 0) ...[
        // (the subscription's price breakdown)
        _KeyValue('Subtotal', taka(asDouble(sub['subtotal_amount']))),
        _KeyValue(
          'Subscriber discount (${rationPercentLabel(asDouble(sub['discount_percent']))})',
          '-${taka(asDouble(sub['discount_amount']))}',
        ),
      ],
      _KeyValue('Monthly total', taka(total)),
      if (paid > 0) _KeyValue('Paid with bKash', taka(paid)),
      if (status == 'pending_review' || status == 'awaiting_payment')
        _KeyValue('To pay', taka(total - paid)),
      if (sub['delivery_address'] != null)
        _KeyValue('Delivery address', '${sub['delivery_address']}'),
      const SizedBox(height: 18),
      if (status == 'awaiting_payment')
        PrimaryButton(
          label: 'Pay ${taka(total - paid)} with bKash',
          icon: Icons.payments_outlined,
          loading: _busy,
          onPressed: _busy ? null : () => _pay(sub),
        ),
      if (status == 'awaiting_payment' && paid == 0) const SizedBox(height: 10),
      if ((status == 'pending_review' || status == 'awaiting_payment') &&
          paid == 0)
        AppOutlineButton(
          label: 'Cancel application',
          onPressed: _busy ? null : () => _cancel(sub),
        ),
      if (canApplyAgain)
        PrimaryButton(
          label: status == 'expired' ? 'Renew monthly ration' : 'Apply again',
          icon: Icons.refresh_rounded,
          onPressed: _apply,
        ),
    ];
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.sub});

  final String status;
  final RowMap sub;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String message) = switch (status) {
      'pending_review' => (
        Icons.hourglass_top_rounded,
        const Color(0xFFB26A00),
        'The Admin is reviewing your application. You can pay once it is '
            'confirmed.',
      ),
      'awaiting_payment' => (
        Icons.task_alt_rounded,
        AppColors.primary,
        'The Admin confirmed your application. Pay the month with bKash to '
            'continue.',
      ),
      'pending_approval' => (
        Icons.pending_actions_rounded,
        const Color(0xFFB26A00),
        'Payment received. The Admin will approve your ration soon.',
      ),
      'active' => (
        Icons.verified_rounded,
        AppColors.primary,
        'Your monthly ration is approved.',
      ),
      'expired' => (
        Icons.event_busy_rounded,
        AppColors.textSecondary,
        'Your ration month has ended. Renew to continue.',
      ),
      'rejected' => (
        Icons.cancel_outlined,
        const Color(0xFFC62828),
        ('${sub['rejected_reason'] ?? ''}'.isEmpty
            ? 'The Admin did not approve this application.'
            : 'Not approved: ${sub['rejected_reason']}'),
      ),
      _ => (
        Icons.info_outline_rounded,
        AppColors.textSecondary,
        rationStatusLabel(status),
      ),
    };
    final refund = status == 'rejected' ? rationRefundLabel(sub) : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rationStatusLabel(status),
                  style: AppText.body.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(message, style: AppText.body.copyWith(height: 1.35)),
                if (refund != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    refund,
                    style: AppText.meta.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Subscription duration: start, end and the days left.
class _DurationCard extends StatelessWidget {
  const _DurationCard({required this.sub});

  final RowMap sub;

  @override
  Widget build(BuildContext context) {
    final length = rationLengthDays(sub);
    final left = rationDaysLeft(sub);
    final progress = length == 0
        ? 0.0
        : ((length - left) / length).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Subscription duration', style: AppText.sectionTitle),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _Date('Starts', sub['starts_on'])),
              Expanded(child: _Date('Ends', sub['ends_on'])),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.mintLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            left == 0
                ? 'Ends today'
                : '$left ${left == 1 ? 'day' : 'days'} left of $length',
            style: AppText.body.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Date extends StatelessWidget {
  const _Date(this.label, this.value);

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppText.meta),
      const SizedBox(height: 2),
      Text(
        rationDate(value),
        style: AppText.body.copyWith(fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.sub});

  final RowMap sub;

  @override
  Widget build(BuildContext context) {
    final lines = sub['items'] is List
        ? List<RowMap>.from(
            (sub['items'] as List).map((e) => Map<String, dynamic>.from(e)),
          )
        : <RowMap>[];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your monthly needs', style: AppText.sectionTitle),
          const SizedBox(height: 8),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${l['name']}',
                          style: AppText.body.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          rationChoiceLabel(l, asDouble(l['qty'])),
                          style: AppText.meta,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    taka(asDouble(l['line_total'])),
                    style: AppText.body.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppText.body.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppText.body.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.mintLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: AppText.body)),
      ],
    ),
  );
}

/// The small "Ration" pill (also shown beside the logo on Home).
class _RationBadge extends StatelessWidget {
  const _RationBadge();

  @override
  Widget build(BuildContext context) =>
      const Align(alignment: Alignment.centerLeft, child: RationBadge());
}

class RationBadge extends StatelessWidget {
  const RationBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFE5483F),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      'Ration',
      style: AppText.body.copyWith(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}
