import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/security/biometric_lock_controller.dart';
import 'pin_keypad.dart';

/// Prompts the user to authenticate using native biometrics / device lock, or
/// falls back cleanly to the offline 4-digit PIN (or PIN setup if enabling lock
/// on a device without screen security).
Future<bool> verifySecurityForSettingsChange({
  required BuildContext context,
  required BiometricLockController lockController,
  bool allowPinSetupIfMissing = false,
}) async {
  final l10n = context.l10n;
  final capability = await lockController.getCapability();
  if (!context.mounted) return false;

  if (capability.canAuthenticate) {
    final auth = await lockController.authenticateWithDevice(
      title: l10n.biometricPromptTitle,
      subtitle: l10n.biometricPromptSettingsSubtitle,
    );
    if (auth.isSuccess) return true;
    if (auth.outcome == BiometricAuthOutcome.cancelled) return false;
    if (!context.mounted) return false;

    // Hardware unavailable / locked out -> try backup PIN if configured.
    if (lockController.hasFallbackPin) {
      return showVerifyPinSheet(context, lockController);
    }
    return false;
  }

  if (lockController.hasFallbackPin) {
    return showVerifyPinSheet(context, lockController);
  }

  if (!allowPinSetupIfMissing) {
    // Edge fallback: device screen lock was removed externally and no PIN exists.
    return true;
  }

  final newPin = await showSetupPinSheet(
    context,
    headerNotice: l10n.backupPinRequiredForLock,
  );
  if (newPin == null) return false;
  await lockController.setFallbackPin(newPin);
  return true;
}

/// Modal sheet guiding the user through entering & confirming a 4-digit PIN.
Future<String?> showSetupPinSheet(
  BuildContext context, {
  String? headerNotice,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _SetupPinSheet(headerNotice: headerNotice),
  );
}

/// Modal sheet verifying the existing 4-digit backup PIN.
Future<bool> showVerifyPinSheet(
  BuildContext context,
  BiometricLockController controller,
) async {
  final verified = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _VerifyPinSheet(controller: controller),
  );
  return verified == true;
}

class _SetupPinSheet extends StatefulWidget {
  const _SetupPinSheet({this.headerNotice});

  final String? headerNotice;

  @override
  State<_SetupPinSheet> createState() => _SetupPinSheetState();
}

class _SetupPinSheetState extends State<_SetupPinSheet> {
  String _firstPin = '';
  String _currentInput = '';
  bool _confirmStep = false;
  String? _errorText;

  void _onDigit(String digit) {
    if (_currentInput.length >= PinKeypad.maxDigits) return;
    setState(() {
      _errorText = null;
      _currentInput += digit;
    });

    if (_currentInput.length == PinKeypad.maxDigits) {
      if (!_confirmStep) {
        setState(() {
          _firstPin = _currentInput;
          _currentInput = '';
          _confirmStep = true;
        });
      } else if (_currentInput == _firstPin) {
        Navigator.of(context).pop(_currentInput);
      } else {
        setState(() {
          _currentInput = '';
          _errorText = context.l10n.pinsDoNotMatch;
        });
      }
    }
  }

  void _onBackspace() {
    if (_currentInput.isEmpty) return;
    setState(() {
      _errorText = null;
      _currentInput = _currentInput.substring(0, _currentInput.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _confirmStep ? l10n.confirmPinTitle : l10n.setupPinTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.headerNotice ??
                  (_confirmStep
                      ? l10n.confirmNewPinSubtitle
                      : l10n.enterNewPinSubtitle),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            PinKeypad(
              pinLength: _currentInput.length,
              errorText: _errorText,
              onDigitPressed: _onDigit,
              onBackspacePressed: _onBackspace,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerifyPinSheet extends StatefulWidget {
  const _VerifyPinSheet({required this.controller});

  final BiometricLockController controller;

  @override
  State<_VerifyPinSheet> createState() => _VerifyPinSheetState();
}

class _VerifyPinSheetState extends State<_VerifyPinSheet> {
  String _currentInput = '';
  String? _errorText;

  void _onDigit(String digit) {
    if (_currentInput.length >= PinKeypad.maxDigits) return;
    setState(() {
      _errorText = null;
      _currentInput += digit;
    });

    if (_currentInput.length == PinKeypad.maxDigits) {
      if (widget.controller.verifyFallbackPin(_currentInput)) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _currentInput = '';
          _errorText = context.l10n.incorrectPinError;
        });
      }
    }
  }

  void _onBackspace() {
    if (_currentInput.isEmpty) return;
    setState(() {
      _errorText = null;
      _currentInput = _currentInput.substring(0, _currentInput.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.verifyPinTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.enterPinSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            PinKeypad(
              pinLength: _currentInput.length,
              errorText: _errorText,
              onDigitPressed: _onDigit,
              onBackspacePressed: _onBackspace,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
