import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_semantic_colors.dart';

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
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final statusMessage = _statusText(l10n);
    final animDuration = AppSemanticColors.motionDuration(
      context,
      const Duration(milliseconds: 360),
    );

    return Scaffold(
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 3),

                // Trust Navy layered brand badge
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.92, end: 1.0),
                  duration: animDuration,
                  curve: Curves.easeOutCubic,
                  builder: (context, scale, child) => Transform.scale(
                    scale: scale,
                    child: child,
                  ),
                  child: Container(
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          semantic.heroStart,
                          semantic.heroEnd,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: semantic.heroEnd.withValues(alpha: 0.24),
                          blurRadius: 26,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.mark_chat_unread_rounded,
                          size: 50,
                          color: semantic.onHero,
                        ),
                        PositionedDirectional(
                          bottom: 12,
                          end: 12,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.secondary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: semantic.heroStart,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.verified_user_rounded,
                              size: 13,
                              color: theme.colorScheme.onSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // App Title
                Text(
                  l10n.appName,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                // Subtitle
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    l10n.splashSubtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),

                const Spacer(flex: 2),

                // Loading Indicator / Status or Structured Error card
                if (!_hasError) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: semantic.cardBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            statusMessage,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Card(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.45,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: theme.colorScheme.error.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Icon(
                            Icons.gpp_maybe_rounded,
                            color: theme.colorScheme.error,
                            size: 32,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            statusMessage,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: _isPermanentlyDenied
                                ? FilledButton.icon(
                                    onPressed: () {
                                      widget.permissionService
                                          .openAppSettingsScreen();
                                    },
                                    icon: const Icon(Icons.settings_outlined),
                                    label: Text(l10n.openAppSettings),
                                  )
                                : FilledButton.icon(
                                    onPressed: _initAndCheckPermissions,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: Text(l10n.retryGrantPermissions),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const Spacer(flex: 1),

                // Bottom Offline Guarantee Pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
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
                        Icons.shield_outlined,
                        size: 16,
                        color: theme.colorScheme.secondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.offlinePrivacyGuarantee,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
