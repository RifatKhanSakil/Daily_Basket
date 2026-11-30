// lib/widgets/app_search_bar.dart
//
// h48, radius 16, white, 1px border, soft shadow, leading search icon in
// primary. Shows a clear button while text is entered and a microphone for
// searching by voice (lib/widgets/voice_search.dart).

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'voice_search.dart';

class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
    this.hint = 'Search for fruits, vegetables, groceries...',
    this.autofocus = false,
    this.voice = true,
  });

  /// Shows the microphone for searching by voice.
  final bool voice;

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final noBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
      borderSide: BorderSide.none,
    );
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.search,
      ),
      alignment: Alignment.center,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          autofocus: autofocus,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textInputAction: TextInputAction.search,
          cursorColor: AppColors.primary,
          style: AppText.body.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body.copyWith(
              fontSize: 13,
              color: AppColors.textHint,
            ),
            filled: false,
            isDense: true,
            border: noBorder,
            enabledBorder: noBorder,
            focusedBorder: noBorder,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 20,
              color: AppColors.primary,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (value.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear search',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.iconGrey,
                    ),
                    onPressed: () {
                      controller.clear();
                      onChanged?.call('');
                    },
                  ),
                if (voice)
                  IconButton(
                    tooltip: 'Search by voice',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.mic_none_rounded,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    onPressed: () => _voiceSearch(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _voiceSearch(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final q = await showVoiceSearch(context);
    if (q == null || q.isEmpty) return;
    controller.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    onChanged?.call(q);
    onSubmitted?.call(q);
  }
}
