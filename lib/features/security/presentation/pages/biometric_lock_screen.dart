import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/security/biometric_lock_controller.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../widgets/pin_keypad.dart';

/// Wraps sensitive financial destinations (`/insights` and `/category/bank`) so
/// the protected widget is neither mounted nor revealed until the session is
/// unlocked in [BiometricLockScope.financialOnly] mode.
class BiometricFinancialGate extends StatelessWidget {
  const BiometricFinancialGate({
    super.key,
    required this.child,
    this.lockController,
    this.showAppBarBack = false,
    this.title,
    this.autoPrompt = true,
  });

  final Widget child;
  final BiometricLockController? lockController;
  final bool showAppBarBack;
  final String? title;
  final bool autoPrompt;

  @override
  Widget build(BuildContext context) {
    final controller =
        lockController ?? AppDependencies.instance.biometricLockController;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isFinancialLocked) {
          return child;
        }
        return BiometricLockScreen(
          lockController: controller,
          isFinancialOnly: true,
          showAppBarBack: showAppBarBack,
          appBarTitle: title,
          autoPrompt: autoPrompt,
        );
      },
    );
  }
}

/// Lock screen requiring native biometrics/device screen lock or fallback
/// 4-digit PIN once per cold app launch.
class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({
    super.key,
    this.lockController,
    this.isFinancialOnly = false,
    this.showAppBarBack = false,
    this.appBarTitle,
    this.autoPrompt = true,
  });

  final BiometricLockController? lockController;
  final bool isFinancialOnly;
  final bool showAppBarBack;
  final String? appBarTitle;
  final bool autoPrompt;

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  late final BiometricLockController _controller;

  bool _checkingCapability = true;
  bool _deviceAuthAvailable = false;
  bool _showPinPad = false;
  bool _authInProgress = false;
  String _pinInput = '';
  String? _statusMessage;
  bool _isErrorMessage = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.lockController ??
        AppDependencies.instance.biometricLockController;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAuthState());
  }

  Future<void> _initAuthState() async {
    final capability = await _controller.getCapability();
    if (!mounted) return;

    setState(() {
      _checkingCapability = false;
      _deviceAuthAvailable = capability.canAuthenticate;
      if (!capability.canAuthenticate && _controller.hasFallbackPin) {
        _showPinPad = true;
      }
    });

    if (widget.autoPrompt && capability.canAuthenticate) {
      await _promptBiometric();
    }
  }

  Future<void> _promptBiometric() async {
    if (_authInProgress || !mounted) return;
    final l10n = context.l10n;
    setState(() {
      _authInProgress = true;
      _statusMessage = null;
      _isErrorMessage = false;
    });

    final result = await _controller.authenticateWithDevice(
      title: l10n.biometricPromptTitle,
      subtitle: widget.isFinancialOnly
          ? l10n.biometricPromptUnlockFinanceSubtitle
          : l10n.biometricPromptUnlockAppSubtitle,
      unlockOnSuccess: true,
    );

    if (!mounted) return;
    setState(() {
      _authInProgress = false;
      if (result.outcome == BiometricAuthOutcome.unavailable) {
        _deviceAuthAvailable = false;
        if (_controller.hasFallbackPin) {
          _showPinPad = true;
        }
        _statusMessage = l10n.biometricUnavailableNotice;
        _isErrorMessage = true;
      } else if (result.outcome == BiometricAuthOutcome.error) {
        _statusMessage = result.errorMessage;
        _isErrorMessage = result.errorMessage != null;
        if (_controller.hasFallbackPin) {
          _showPinPad = true;
        }
      }
    });
  }

  void _onPinDigit(String digit) {
    if (_pinInput.length >= PinKeypad.maxDigits) return;
    setState(() {
      _statusMessage = null;
      _isErrorMessage = false;
      _pinInput += digit;
    });

    if (_pinInput.length == PinKeypad.maxDigits) {
      final ok = _controller.verifyFallbackPin(
        _pinInput,
        unlockOnSuccess: true,
      );
      if (!ok) {
        HapticFeedback.heavyImpact();
        setState(() {
          _pinInput = '';
          _statusMessage = context.l10n.incorrectPinError;
          _isErrorMessage = true;
        });
      }
    }
  }

  void _onPinBackspace() {
    if (_pinInput.isEmpty) return;
    setState(() {
      _statusMessage = null;
      _isErrorMessage = false;
      _pinInput = _pinInput.substring(0, _pinInput.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;

    final title = widget.isFinancialOnly
        ? l10n.lockFinancialTitle
        : l10n.lockAppTitle;
    final subtitle = widget.isFinancialOnly
        ? l10n.lockFinancialSubtitle
        : l10n.lockAppSubtitle;
    final vaultBadge = widget.isFinancialOnly
        ? l10n.financialVaultBadge
        : l10n.appLockVaultBadge;
    final badgeIcon = widget.isFinancialOnly
        ? Icons.account_balance_rounded
        : Icons.lock_outline_rounded;

    final scaffold = Scaffold(
      appBar: (widget.isFinancialOnly || widget.showAppBarBack)
          ? AppBar(
              title: Text(widget.appBarTitle ?? title),
              automaticallyImplyLeading: widget.showAppBarBack,
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: semantic.subtleSurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: semantic.cardBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 15,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          vaultBadge,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [semantic.heroStart, semantic.heroEnd],
                      ),
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: semantic.heroEnd.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(
                      _showPinPad ? Icons.pin_outlined : badgeIcon,
                      size: 40,
                      color: semantic.onHero,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (_checkingCapability)
                    const CircularProgressIndicator()
                  else if (_showPinPad && _controller.hasFallbackPin) ...[
                    PinKeypad(
                      pinLength: _pinInput.length,
                      errorText: _isErrorMessage ? _statusMessage : null,
                      onDigitPressed: _onPinDigit,
                      onBackspacePressed: _onPinBackspace,
                    ),
                    if (_deviceAuthAvailable) ...[
                      const SizedBox(height: 16),
                      TextButton.icon(
                        onPressed: _authInProgress
                            ? null
                            : () {
                                setState(() {
                                  _showPinPad = false;
                                  _pinInput = '';
                                  _statusMessage = null;
                                });
                                _promptBiometric();
                              },
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: Text(l10n.useBiometricButton),
                      ),
                    ],
                  ] else ...[
                    if (_statusMessage != null) ...[
                      Text(
                        _statusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _isErrorMessage
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_deviceAuthAvailable)
                      FilledButton.icon(
                        onPressed: _authInProgress ? null : _promptBiometric,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: Text(l10n.useBiometricButton),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 50),
                        ),
                      ),
                    if (_controller.hasFallbackPin) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            _showPinPad = true;
                            _statusMessage = null;
                            _isErrorMessage = false;
                          });
                        },
                        icon: const Icon(Icons.dialpad_rounded),
                        label: Text(l10n.useAppPinButton),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 48),
                        ),
                      ),
                    ],
                    if (!_deviceAuthAvailable && !_controller.hasFallbackPin) ...[
                      Text(
                        l10n.biometricUnavailableNoPinNotice,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _authInProgress ? null : _initAuthState,
                        child: Text(l10n.retry),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // Prevent Android back navigation from bypassing full-app lock.
    if (!widget.isFinancialOnly && !widget.showAppBarBack) {
      return PopScope(canPop: false, child: scaffold);
    }
    return scaffold;
  }
}
