import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';

/// Compact 4-digit PIN entry widget with animated dot indicators and an
/// LTR-ordered numeric keypad displaying localized digits (`۰-۹` / `0-9`).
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
                duration: const Duration(milliseconds: 140),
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
        SizedBox(
          height: 20,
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
                  const SizedBox(width: 72, height: 50),
                  const SizedBox(width: 14),
                  _DigitButton(
                    key: const ValueKey('pin_key_0'),
                    label: l10n.digits('0'),
                    onTap: () => onDigitPressed('0'),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 72,
                    height: 50,
                    child: IconButton(
                      key: const ValueKey('pin_backspace'),
                      onPressed: pinLength > 0 ? onBackspacePressed : null,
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
            onTap: () => onDigitPressed(digits[i]),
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
    return SizedBox(
      width: 72,
      height: 50,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(25),
        child: InkWell(
          borderRadius: BorderRadius.circular(25),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
