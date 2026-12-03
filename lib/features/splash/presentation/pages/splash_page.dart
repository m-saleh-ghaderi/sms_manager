import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/router/app_router.dart';

enum _SplashStatus {
  initializing,
  checking,
  permanentlyDenied,
  denied,
}

/// Splash & Loading screen shown on app launch.
///
/// Follows Single Responsibility Principle (SRP):
/// 1. Displays app branding and loading status.
/// 2. Automatically requests necessary SMS and Contacts permissions.
/// 3. Navigates directly to HomePage upon permission approval.
/// 4. Provides recovery actions if permissions are denied.
class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    this.permissionService = const PermissionService(),
  });

  final IPermissionService permissionService;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  _SplashStatus _status = _SplashStatus.initializing;

  bool get _hasError =>
      _status == _SplashStatus.permanentlyDenied ||
      _status == _SplashStatus.denied;

  bool get _isPermanentlyDenied =>
      _status == _SplashStatus.permanentlyDenied;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initAndCheckPermissions();
    });
  }

  Future<void> _initAndCheckPermissions() async {
    setState(() => _status = _SplashStatus.checking);

    // Slight delay for smooth visual transition
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;

    final status = await widget.permissionService.requestRequiredPermissions();
    if (!mounted) return;

    switch (status) {
      case AppPermissionStatus.granted:
        context.go(AppRouter.homePath);
      case AppPermissionStatus.permanentlyDenied:
        setState(() => _status = _SplashStatus.permanentlyDenied);
      case AppPermissionStatus.denied:
        setState(() => _status = _SplashStatus.denied);
    }
  }

  String _statusText(AppLocalizations l10n) {
    return switch (_status) {
      _SplashStatus.initializing => l10n.splashInitStatus,
      _SplashStatus.checking => l10n.splashCheckingPermissions,
      _SplashStatus.permanentlyDenied => l10n.splashPermPermanentlyDenied,
      _SplashStatus.denied => l10n.splashPermDenied,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final statusMessage = _statusText(l10n);

    return Scaffold(
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 3),

                // App Brand Icon
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(alpha: 0.15),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.mark_chat_unread_rounded,
                    size: 54,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),

                // App Title
                Text(
                  l10n.appName,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),

                // Subtitle
                Text(
                  l10n.splashSubtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),

                const Spacer(flex: 2),

                // Loading Indicator / Status or Error actions
                if (!_hasError) ...[
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    statusMessage,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ] else ...[
                  Icon(
                    Icons.info_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 32,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    statusMessage,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (_isPermanentlyDenied)
                    FilledButton.icon(
                      onPressed: () {
                        widget.permissionService.openAppSettingsScreen();
                      },
                      icon: const Icon(Icons.settings_outlined),
                      label: Text(l10n.openAppSettings),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _initAndCheckPermissions,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(l10n.retryGrantPermissions),
                    ),
                ],

                const Spacer(flex: 1),

                // Bottom Offline Guarantee Note
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.offlinePrivacyGuarantee,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
