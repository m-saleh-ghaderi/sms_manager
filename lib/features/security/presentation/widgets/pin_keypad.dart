import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Compact 4-digit PIN entry widget with animated dot indicators, haptic
/// feedback, and an LTR-ordered numeric keypad with localized digits (`۰-۹` / `0-9`).
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.pinLength,
    required this.onDigitPressed,
    required this.onBackspacePressed,
    this.errorText,
  });

  static const int maxDigits = 4;

  final int pinLength;
  final ValueChanged<String> onDigitPressed;
  final VoidCallback onBackspacePressed;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final dotAnimDuration = AppSemanticColors.motionDuration(
      context,
      const Duration(milliseconds: 140),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 4-dot PIN indicator (LTR so dots fill consistently left-to-right).
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(maxDigits, (index) {
              final filled = index < pinLength;
              return AnimatedContainer(
                duration: dotAnimDuration,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: filled ? 16 : 14,
                height: filled ? 16 : 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled
                      ? (errorText != null
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary)
                      : Colors.transparent,
                  border: Border.all(
                    color: errorText != null
                        ? theme.colorScheme.error
                        : (filled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline),
                    width: 2,
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 22),
          child: errorText != null
              ? Text(
                  errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                )
              : null,
        ),
        const SizedBox(height: 8),

        // Keypad grid kept LTR so 1-2-3 order matches physical phone keypads.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildRow(context, l10n, const ['1', '2', '3']),
              const SizedBox(height: 10),
              _buildRow(context, l10n, const ['4', '5', '6']),
              const SizedBox(height: 10),
              _buildRow(context, l10n, const ['7', '8', '9']),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 76, height: 52),
                  const SizedBox(width: 14),
                  _DigitButton(
                    key: const ValueKey('pin_key_0'),
                    label: l10n.digits('0'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onDigitPressed('0');
                    },
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 76,
                    height: 52,
                    child: IconButton(
                      key: const ValueKey('pin_backspace'),
                      tooltip: l10n.pinBackspaceLabel,
                      onPressed: pinLength > 0
                          ? () {
                              HapticFeedback.lightImpact();
                              onBackspacePressed();
                            }
                          : null,
                      icon: const Icon(Icons.backspace_outlined, size: 22),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    AppLocalizations l10n,
    List<String> digits,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) const SizedBox(width: 14),
          _DigitButton(
            key: ValueKey('pin_key_${digits[i]}'),
            label: l10n.digits(digits[i]),
            onTap: () {
              HapticFeedback.lightImpact();
              onDigitPressed(digits[i]);
            },
          ),
        ],
      ],
    );
  }
}

class _DigitButton extends StatelessWidget {
  const _DigitButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    return SizedBox(
      width: 76,
      height: 52,
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: semantic.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: AppTextStyles.tabular(
                theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
