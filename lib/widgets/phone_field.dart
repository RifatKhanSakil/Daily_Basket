// lib/widgets/phone_field.dart
//
// Mobile number with a country code: a country button (flag + dial code,
// Bangladesh +880 by default) and the number itself — digits only, at most
// 11 digits as typed (PRD rule). Gives the international (E.164) form
// for Supabase phone sign-in and the local digits stored on the profile.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class Country {
  const Country(
    this.name,
    this.flag,
    this.dialCode, {
    required this.minDigits,
    required this.maxDigits,
    this.example,
  });

  final String name;
  final String flag;

  /// Without "+", e.g. "880".
  final String dialCode;

  /// Length of the number without the leading 0 (trunk prefix).
  final int minDigits;
  final int maxDigits;
  final String? example;
}

const List<Country> kCountries = [
  Country(
    'Bangladesh',
    '🇧🇩',
    '880',
    minDigits: 10,
    maxDigits: 10,
    example: '01712345678',
  ),
  Country('India', '🇮🇳', '91', minDigits: 10, maxDigits: 10),
  Country('Pakistan', '🇵🇰', '92', minDigits: 10, maxDigits: 10),
  Country('Nepal', '🇳🇵', '977', minDigits: 10, maxDigits: 10),
  Country('Sri Lanka', '🇱🇰', '94', minDigits: 9, maxDigits: 9),
  Country('Saudi Arabia', '🇸🇦', '966', minDigits: 9, maxDigits: 9),
  Country('United Arab Emirates', '🇦🇪', '971', minDigits: 9, maxDigits: 9),
  Country('Qatar', '🇶🇦', '974', minDigits: 8, maxDigits: 8),
  Country('Kuwait', '🇰🇼', '965', minDigits: 8, maxDigits: 8),
  Country('Oman', '🇴🇲', '968', minDigits: 8, maxDigits: 8),
  Country('Malaysia', '🇲🇾', '60', minDigits: 9, maxDigits: 10),
  Country('Singapore', '🇸🇬', '65', minDigits: 8, maxDigits: 8),
  Country('United Kingdom', '🇬🇧', '44', minDigits: 10, maxDigits: 10),
  Country('United States', '🇺🇸', '1', minDigits: 10, maxDigits: 10),
  Country('Canada', '🇨🇦', '1', minDigits: 10, maxDigits: 10),
  Country('Australia', '🇦🇺', '61', minDigits: 9, maxDigits: 9),
];

Country get kDefaultCountry => kCountries.first;

/// The number without leading zeros (the trunk prefix), e.g. "01712…" →
/// "1712…".
String significantDigits(String national) =>
    national.replaceFirst(RegExp(r'^0+'), '');

/// International E.164 form, e.g. +8801712345678.
String e164Phone(Country country, String national) =>
    '+${country.dialCode}${significantDigits(national.trim())}';

/// Digits stored on the profile / orders (max 11, digits only): the number
/// as people write it locally. Bangladesh numbers get their leading 0.
String localPhoneDigits(Country country, String national) {
  final sig = significantDigits(national.trim());
  return country.dialCode == '880' ? '0$sig' : sig;
}

String? validatePhoneFor(Country country, String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'Mobile number is required';
  if (!RegExp(r'^[0-9]{1,11}$').hasMatch(v)) {
    return 'Digits only, maximum 11 digits';
  }
  final n = significantDigits(v).length;
  if (n < country.minDigits || n > country.maxDigits) {
    return country.minDigits == country.maxDigits
        ? 'Enter a valid ${country.name} number (${country.minDigits} digits after +${country.dialCode})'
        : 'Enter a valid ${country.name} number';
  }
  return null;
}

class PhoneField extends StatefulWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.country,
    required this.onCountryChanged,
    this.label = 'Mobile number',
    this.textInputAction,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final Country country;
  final ValueChanged<Country> onCountryChanged;
  final String label;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<Country>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.background,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Choose country', style: AppText.sectionTitle),
            ),
            for (final c in kCountries)
              ListTile(
                leading: Text(c.flag, style: const TextStyle(fontSize: 22)),
                title: Text(c.name, style: AppText.body.copyWith(fontSize: 14)),
                trailing: Text(
                  '+${c.dialCode}',
                  style: AppText.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                selected: c.name == widget.country.name,
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (picked != null) widget.onCountryChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
      borderSide: BorderSide(color: c, width: w),
    );
    final error = Theme.of(context).colorScheme.error;
    final c = widget.country;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppText.fieldLabel),
        const SizedBox(height: 7),
        TextFormField(
          controller: widget.controller,
          keyboardType: TextInputType.phone,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          maxLength: 11,
          cursorColor: AppColors.primary,
          validator: (v) => validatePhoneFor(c, v),
          style: AppText.body.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: c.example ?? 'Mobile number',
            hintStyle: AppText.body.copyWith(
              fontSize: 14,
              color: AppColors.inputHint,
            ),
            counterText: '',
            filled: true,
            fillColor: AppColors.surface,
            constraints: const BoxConstraints(minHeight: 52),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            prefixIcon: Semantics(
              button: true,
              label: 'Country code, ${c.name} +${c.dialCode}',
              child: InkWell(
                onTap: _pickCountry,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(AppRadius.button),
                ),
                child: Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: const BoxDecoration(
                    border: Border(
                      right: BorderSide(color: AppColors.inputBorder),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.flag, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 6),
                      Text(
                        '+${c.dialCode}',
                        style: AppText.body.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: AppColors.iconGrey,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            border: border(AppColors.inputBorder),
            enabledBorder: border(AppColors.inputBorder),
            focusedBorder: border(AppColors.primary, 1.4),
            errorBorder: border(error),
            focusedErrorBorder: border(error, 1.4),
          ),
        ),
      ],
    );
  }
}
