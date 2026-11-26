// lib/widgets/app_text_field.dart
//
// Label above (12 w700 #444), 7px gap, h52 field, radius 16, white, 1px
// inputBorder (focus: primary), text 14 w500, placeholder inputHint,
// horizontal padding 16. Password fields get an eye toggle (19px, #777).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.validator,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.onFieldSubmitted,
    this.onChanged,
    this.autofillHints,
    this.maxLength,
    this.maxLines = 1,
    this.password = false,
    this.enabled = true,
    this.textCapitalization = TextCapitalization.none,
    this.prefixIcon,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final int maxLines;
  final bool password;
  final bool enabled;
  final TextCapitalization textCapitalization;
  final IconData? prefixIcon;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
      borderSide: BorderSide(color: c, width: w),
    );
    final error = Theme.of(context).colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppText.fieldLabel),
        const SizedBox(height: 7),
        TextFormField(
          controller: widget.controller,
          enabled: widget.enabled,
          validator: widget.validator,
          keyboardType: widget.keyboardType,
          inputFormatters: widget.inputFormatters,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          onChanged: widget.onChanged,
          autofillHints: widget.autofillHints,
          maxLength: widget.maxLength,
          maxLines: widget.password ? 1 : widget.maxLines,
          minLines: 1,
          obscureText: widget.password && _obscure,
          textCapitalization: widget.textCapitalization,
          cursorColor: AppColors.primary,
          style: AppText.body.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: AppText.body.copyWith(
              fontSize: 14,
              color: AppColors.inputHint,
            ),
            counterText: '',
            filled: true,
            fillColor: AppColors.surface,
            isDense: false,
            constraints: widget.maxLines > 1
                ? null
                : const BoxConstraints(minHeight: 52),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            prefixIcon: widget.prefixIcon == null
                ? null
                : Icon(widget.prefixIcon, size: 19, color: AppColors.iconGrey),
            suffixIcon: widget.password
                ? IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                      color: AppColors.iconToggle,
                    ),
                  )
                : null,
            border: border(AppColors.inputBorder),
            enabledBorder: border(AppColors.inputBorder),
            disabledBorder: border(AppColors.border),
            focusedBorder: border(AppColors.primary, 1.4),
            errorBorder: border(error),
            focusedErrorBorder: border(error, 1.4),
          ),
        ),
      ],
    );
  }
}
