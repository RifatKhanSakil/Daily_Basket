// lib/widgets/invoice_button.dart
//
// Downloads an order's branded PDF invoice (available once the order is
// confirmed). Shows a spinner while the PDF is generated. With
// enabled: false it is shown greyed out (e.g. for a pending order).

import 'package:flutter/material.dart';

import '../invoice_pdf.dart';
import '../theme/app_theme.dart';

class InvoiceButton extends StatefulWidget {
  const InvoiceButton({
    super.key,
    required this.orderId,
    this.compact = false,
    this.enabled = true,
    this.disabledTooltip = 'Available once the order is confirmed',
  });

  final Object orderId;

  /// true → small pill for list rows; false → full-width h48 outline button.
  final bool compact;

  /// false → greyed out and not tappable.
  final bool enabled;

  /// Explains why the button is disabled.
  final String disabledTooltip;

  @override
  State<InvoiceButton> createState() => _InvoiceButtonState();
}

class _InvoiceButtonState extends State<InvoiceButton> {
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    await downloadInvoice(context, widget.orderId);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    final fg = enabled ? AppColors.primary : AppColors.textHint;
    final icon = _busy
        ? const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          )
        : Icon(
            Icons.file_download_outlined,
            size: widget.compact ? 16 : 18,
            color: fg,
          );
    final label = Text(
      widget.compact ? 'Invoice' : 'Download invoice (PDF)',
      style: AppText.body.copyWith(
        fontSize: widget.compact ? 12 : 14,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    );
    final radius = BorderRadius.circular(
      widget.compact ? AppRadius.small : AppRadius.button,
    );

    final button = Semantics(
      button: true,
      enabled: enabled,
      label: enabled ? 'Download invoice' : widget.disabledTooltip,
      child: Material(
        color: widget.compact
            ? (enabled ? AppColors.mintLight : AppColors.productImageBg)
            : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: widget.compact
              ? BorderSide.none
              : BorderSide(
                  color: enabled ? AppColors.primary : AppColors.border,
                ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: (!enabled || _busy) ? null : _download,
          child: Container(
            height: widget.compact ? 34 : 48,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 12 : 16),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [icon, const SizedBox(width: 6), label],
            ),
          ),
        ),
      ),
    );

    return enabled
        ? button
        : Tooltip(message: widget.disabledTooltip, child: button);
  }
}
