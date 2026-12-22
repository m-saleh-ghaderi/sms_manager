import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/locale_controller.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/security/biometric_lock_controller.dart';
import '../../../../core/services/custom_rules_controller.dart';
import '../../../../core/services/notifications_controller.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../../../domain/usecases/reclassify_messages_usecase.dart';
import '../../../security/presentation/widgets/pin_dialogs.dart';
import '../widgets/reclassify_dialog.dart';
import 'custom_rules_page.dart';

/// Settings page: app preferences, language, theme customization, and backup.
///
/// Tab 3 of the bottom navigation shell.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.themeController,
    this.localeController,
    this.biometricLockController,
    this.notificationsController,
    this.permissionService,
    this.customRulesController,
    this.reclassifyUseCase,
  });

  final ThemeController? themeController;
  final LocaleController? localeController;
  final BiometricLockController? biometricLockController;
  final NotificationsController? notificationsController;
  final IPermissionService? permissionService;
  final CustomRulesController? customRulesController;
  final ReclassifyMessagesUseCase? reclassifyUseCase;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  late final ThemeController _themeController;
  late final LocaleController _localeController;
  late final BiometricLockController _biometricController;
  late final NotificationsController _notificationsController;
  late final IPermissionService _permissionService;
  late final CustomRulesController _customRulesController;
  bool _securityBusy = false;
  bool _notificationBusy = false;
  bool _awaitingNotificationSettingsReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themeController =
        widget.themeController ?? AppDependencies.instance.themeController;
    _localeController =
        widget.localeController ?? AppDependencies.instance.localeController;
    _biometricController = widget.biometricLockController ??
        AppDependencies.instance.biometricLockController;
    _notificationsController = widget.notificationsController ??
        AppDependencies.instance.notificationsController;
    _permissionService =
        widget.permissionService ?? const PermissionService();
    _customRulesController = widget.customRulesController ??
        AppDependencies.instance.customRulesController;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _awaitingNotificationSettingsReturn) {
      _awaitingNotificationSettingsReturn = false;
      _recheckNotificationPermissionAfterSettings();
    }
  }

  Future<void> _recheckNotificationPermissionAfterSettings() async {
    if (_notificationBusy || _notificationsController.isEnabled) return;
    _notificationBusy = true;
    try {
      final status = await _permissionService.requestNotificationPermission();
      if (!mounted) return;
      if (status == AppPermissionStatus.granted) {
        await _notificationsController.setEnabled(true);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.notificationsEnabledNotice)),
        );
      }
    } finally {
      _notificationBusy = false;
    }
  }

  IconData _themeModeIcon(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.system => Icons.brightness_auto_rounded,
    };
  }

  Future<void> _showThemePickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final l10n = sheetContext.l10n;
        final currentMode = _themeController.themeMode;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.chooseThemeTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                _PreferenceOptionTile(
                  title: l10n.themeLightTitle,
                  subtitle: l10n.themeLightSubtitle,
                  icon: Icons.light_mode_rounded,
                  selected: currentMode == ThemeMode.light,
                  onTap: () {
                    _themeController.setThemeMode(ThemeMode.light);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                _PreferenceOptionTile(
                  title: l10n.themeDarkTitle,
                  subtitle: l10n.themeDarkSubtitle,
                  icon: Icons.dark_mode_rounded,
                  selected: currentMode == ThemeMode.dark,
                  onTap: () {
                    _themeController.setThemeMode(ThemeMode.dark);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                _PreferenceOptionTile(
                  title: l10n.themeSystemTitle,
                  subtitle: l10n.themeSystemSubtitle,
                  icon: Icons.brightness_auto_rounded,
                  selected: currentMode == ThemeMode.system,
                  onTap: () {
                    _themeController.setThemeMode(ThemeMode.system);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLanguagePickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final l10n = sheetContext.l10n;
        final currentCode = _localeController.locale.languageCode;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.chooseLanguageTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                _PreferenceOptionTile(
                  title: l10n.persianLanguageTitle,
                  subtitle: l10n.persianLanguageSubtitle,
                  icon: Icons.translate_rounded,
                  selected: currentCode == 'fa',
                  onTap: () {
                    _localeController.setLocale(LocaleController.defaultLocale);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                _PreferenceOptionTile(
                  title: l10n.englishLanguageTitle,
                  subtitle: l10n.englishLanguageSubtitle,
                  icon: Icons.language_rounded,
                  selected: currentCode == 'en',
                  onTap: () {
                    _localeController.setLocale(LocaleController.englishLocale);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleNotificationsToggle(bool enable) async {
    if (_notificationBusy) return;
    _notificationBusy = true;
    try {
      final messenger = ScaffoldMessenger.of(context);
      final l10n = context.l10n;
      messenger.hideCurrentSnackBar();

      if (!enable) {
        await _notificationsController.setEnabled(false);
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.notificationsDisabledNotice)),
        );
        return;
      }

      final permStatus =
          await _permissionService.requestNotificationPermission();
      if (!mounted) return;

      switch (permStatus) {
        case AppPermissionStatus.granted:
          await _notificationsController.setEnabled(true);
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.notificationsEnabledNotice)),
          );
        case AppPermissionStatus.permanentlyDenied:
          messenger.showSnackBar(
            SnackBar(
              content: Text(l10n.notificationsPermissionPermanentlyDenied),
              action: SnackBarAction(
                label: l10n.openAppSettings,
                onPressed: () {
                  _awaitingNotificationSettingsReturn = true;
                  _permissionService.openAppSettingsScreen();
                },
              ),
            ),
          );
        case AppPermissionStatus.denied:
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.notificationsPermissionDenied)),
          );
      }
    } finally {
      _notificationBusy = false;
    }
  }

  Future<void> _handleBiometricToggle(bool enable) async {
    if (_securityBusy) return;
    _securityBusy = true;
    try {
      final verified = await verifySecurityForSettingsChange(
        context: context,
        lockController: _biometricController,
        allowPinSetupIfMissing: enable,
      );
      if (!mounted) return;

      final l10n = context.l10n;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      if (!verified) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.authRequiredCancelled)),
        );
        return;
      }

      await _biometricController.setEnabled(enable);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            enable ? l10n.biometricEnabledNotice : l10n.biometricDisabledNotice,
          ),
        ),
      );
    } finally {
      _securityBusy = false;
    }
  }

  Future<void> _showLockScopeSheet() async {
    if (_securityBusy) return;
    _securityBusy = true;
    try {
      final selected = await showModalBottomSheet<BiometricLockScope>(
        context: context,
        useRootNavigator: true,
        builder: (sheetContext) {
          final theme = Theme.of(sheetContext);
          final l10n = sheetContext.l10n;
          final currentScope = _biometricController.scope;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.chooseLockScopeTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _PreferenceOptionTile(
                    title: l10n.lockScopeFinancialTitle,
                    subtitle: l10n.lockScopeFinancialSubtitle,
                    icon: Icons.account_balance_outlined,
                    selected: currentScope == BiometricLockScope.financialOnly,
                    onTap: () => Navigator.of(sheetContext)
                        .pop(BiometricLockScope.financialOnly),
                  ),
                  _PreferenceOptionTile(
                    title: l10n.lockScopeFullAppTitle,
                    subtitle: l10n.lockScopeFullAppSubtitle,
                    icon: Icons.phonelink_lock_rounded,
                    selected: currentScope == BiometricLockScope.fullApp,
                    onTap: () => Navigator.of(sheetContext)
                        .pop(BiometricLockScope.fullApp),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted || selected == null || selected == _biometricController.scope) {
        return;
      }

      if (_biometricController.isEnabled) {
        final verified = await verifySecurityForSettingsChange(
          context: context,
          lockController: _biometricController,
        );
        if (!mounted) return;
        if (!verified) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.authRequiredCancelled)),
          );
          return;
        }
      }

      await _biometricController.setScope(selected);
    } finally {
      _securityBusy = false;
    }
  }

  Future<void> _handleBackupPinTap() async {
    if (_securityBusy) return;
    _securityBusy = true;
    try {
      if (!_biometricController.hasFallbackPin) {
        if (_biometricController.isEnabled) {
          final verified = await verifySecurityForSettingsChange(
            context: context,
            lockController: _biometricController,
          );
          if (!mounted) return;
          if (!verified) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.l10n.authRequiredCancelled)),
            );
            return;
          }
        }
        final pin = await showSetupPinSheet(context);
        if (!mounted || pin == null) return;
        await _biometricController.setFallbackPin(pin);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupPinSavedNotice)),
        );
        return;
      }

      final action = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        builder: (sheetContext) {
          final theme = Theme.of(sheetContext);
          final l10n = sheetContext.l10n;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.backupPinActionsTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    leading: const Icon(Icons.edit_rounded),
                    title: Text(l10n.changeBackupPin),
                    onTap: () => Navigator.of(sheetContext).pop('change'),
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                    title: Text(
                      l10n.removeBackupPin,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop('remove'),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted || action == null) return;

      if (action == 'remove' && _biometricController.isEnabled) {
        final capability = await _biometricController.getCapability();
        if (!mounted) return;
        if (!capability.canAuthenticate) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.cannotRemoveLastPinNotice)),
          );
          return;
        }
      }

      final verified = await verifySecurityForSettingsChange(
        context: context,
        lockController: _biometricController,
      );
      if (!mounted) return;
      if (!verified) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.authRequiredCancelled)),
        );
        return;
      }

      if (action == 'change') {
        final pin = await showSetupPinSheet(context);
        if (!mounted || pin == null) return;
        await _biometricController.setFallbackPin(pin);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupPinSavedNotice)),
        );
      } else if (action == 'remove') {
        await _biometricController.clearFallbackPin();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.backupPinRemovedNotice)),
        );
      }
    } finally {
      _securityBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final platformBrightness = MediaQuery.platformBrightnessOf(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          // Hero App Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [semantic.heroStart, semantic.heroEnd],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.appName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: semantic.onHero,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l10n.appVersionOffline,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.onHeroMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Section 1: Appearance & Display
          _SectionHeader(title: l10n.sectionAppearance),
          Card(
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: _themeController,
                  builder: (context, _) {
                    final currentMode = _themeController.themeMode;
                    final isDark =
                        _themeController.isDarkActive(platformBrightness);

                    return Column(
                      children: [
                        ListTile(
                          leading: _SettingIconBox(
                            icon: _themeModeIcon(currentMode),
                            color: theme.colorScheme.primary,
                          ),
                          title: Text(l10n.themeSettingTitle),
                          subtitle: Text(l10n.themeModeLabel(currentMode)),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 15,
                          ),
                          onTap: _showThemePickerSheet,
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          secondary: _SettingIconBox(
                            icon: isDark
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_outlined,
                            color: AppColors.discount,
                          ),
                          title: Text(l10n.darkModeSwitchTitle),
                          subtitle: Text(
                            isDark
                                ? l10n.darkModeEnabled
                                : l10n.darkModeDisabled,
                          ),
                          value: isDark,
                          onChanged: (enabled) {
                            _themeController.setThemeMode(
                              enabled ? ThemeMode.dark : ThemeMode.light,
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
                const Divider(height: 1),
                ListenableBuilder(
                  listenable: _localeController,
                  builder: (context, _) => ListTile(
                    leading: const _SettingIconBox(
                      icon: Icons.language_rounded,
                      color: AppColors.travel,
                    ),
                    title: Text(l10n.languageSettingTitle),
                    subtitle: Text(l10n.currentLanguageName),
                    trailing: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                    ),
                    onTap: _showLanguagePickerSheet,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _SettingIconBox(
                    icon: Icons.font_download_outlined,
                    color: AppColors.unknown,
                  ),
                  title: Text(l10n.fontSettingTitle),
                  subtitle: Text(l10n.fontSettingSubtitle),
                  trailing: _SettingStatusBadge(label: l10n.builtInBadge),
                ),
              ],
            ),
          ),

          // Section 2: Security & Privacy
          _SectionHeader(title: l10n.sectionSecurity),
          Card(
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: _biometricController,
                  builder: (context, _) {
                    final isLockedEnabled = _biometricController.isEnabled;
                    return Column(
                      children: [
                        SwitchListTile(
                          secondary: _SettingIconBox(
                            icon: isLockedEnabled
                                ? Icons.lock_rounded
                                : Icons.fingerprint_rounded,
                            color: AppColors.bank,
                          ),
                          title: Text(l10n.biometricTitle),
                          subtitle: Text(
                            isLockedEnabled
                                ? l10n.biometricEnabledSubtitle(
                                    _biometricController.scope,
                                  )
                                : l10n.biometricSubtitle,
                          ),
                          value: isLockedEnabled,
                          onChanged: _handleBiometricToggle,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const _SettingIconBox(
                            icon: Icons.shield_outlined,
                            color: AppColors.order,
                          ),
                          title: Text(l10n.lockScopeTitle),
                          subtitle: Text(
                            l10n.lockScopeLabel(_biometricController.scope),
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 15,
                          ),
                          onTap: _showLockScopeSheet,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const _SettingIconBox(
                            icon: Icons.pin_outlined,
                            color: AppColors.bill,
                          ),
                          title: Text(l10n.backupPinTitle),
                          subtitle: Text(
                            _biometricController.hasFallbackPin
                                ? l10n.backupPinSetSubtitle
                                : l10n.backupPinNotSetSubtitle,
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 15,
                          ),
                          onTap: _handleBackupPinTap,
                        ),
                      ],
                    );
                  },
                ),
                const Divider(height: 1),
                ListenableBuilder(
                  listenable: _notificationsController,
                  builder: (context, _) {
                    final notifEnabled = _notificationsController.isEnabled;
                    return SwitchListTile(
                      secondary: _SettingIconBox(
                        icon: notifEnabled
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        color: notifEnabled
                            ? AppColors.contacts
                            : AppColors.unknown,
                      ),
                      title: Text(l10n.notificationsTitle),
                      subtitle: Text(
                        notifEnabled
                            ? l10n.notificationsSubtitle
                            : l10n.notificationsDisabledSubtitle,
                      ),
                      value: notifEnabled,
                      onChanged: _handleNotificationsToggle,
                    );
                  },
                ),
              ],
            ),
          ),

          // Section 3: Data & Classification
          _SectionHeader(title: l10n.sectionData),
          Card(
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: _customRulesController,
                  builder: (context, _) => ListTile(
                    leading: const _SettingIconBox(
                      icon: Icons.rule_rounded,
                      color: AppColors.discount,
                    ),
                    title: Text(l10n.customRulesTitle),
                    subtitle: Text(
                      l10n.customRulesActiveCountSubtitle(
                        _customRulesController.activeCount,
                        _customRulesController.rules.length,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                    ),
                    onTap: () {
                      if (GoRouter.maybeOf(context) != null &&
                          widget.customRulesController == null &&
                          widget.reclassifyUseCase == null) {
                        context.push(AppRouter.customRulesPath);
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CustomRulesPage(
                              rulesController: _customRulesController,
                              reclassifyUseCase: widget.reclassifyUseCase,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _SettingIconBox(
                    icon: Icons.sync_rounded,
                    color: AppColors.recent,
                  ),
                  title: Text(l10n.reclassifyTitle),
                  subtitle: Text(l10n.reclassifySubtitle),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () async {
                    final report = await showReclassifyAllDialog(
                      context,
                      rulesController: _customRulesController,
                      useCase: widget.reclassifyUseCase,
                    );
                    if (!context.mounted || report == null) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            context.l10n.reclassifyDoneMessage(
                              report.movedCount,
                              report.metadataUpdatedCount,
                            ),
                          ),
                        ),
                      );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _SettingIconBox(
                    icon: Icons.backup_outlined,
                    color: AppColors.government,
                  ),
                  title: Text(l10n.backupTitle),
                  subtitle: Text(l10n.backupSubtitle),
                  trailing: _SettingStatusBadge(label: l10n.comingSoonBadge),
                  onTap: () {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text(l10n.phaseTwoNotice)),
                      );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          // About Card
          Card(
            child: ListTile(
              leading: _SettingIconBox(
                icon: Icons.info_outline_rounded,
                color: theme.colorScheme.primary,
              ),
              title: Text(l10n.aboutTitle),
              subtitle: Text(l10n.aboutSubtitle),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingIconBox extends StatelessWidget {
  const _SettingIconBox({
    required this.icon,
    required this.color,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final readable = AppSemanticColors.readableAccent(color, theme.brightness);

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 20, color: readable),
    );
  }
}

class _SettingStatusBadge extends StatelessWidget {
  const _SettingStatusBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: semantic.subtleSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: semantic.cardBorder, width: 0.8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PreferenceOptionTile extends StatelessWidget {
  const _PreferenceOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: selected,
      selectedTileColor: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
      leading: Icon(
        icon,
        color: selected ? theme.colorScheme.primary : null,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      subtitle: Text(subtitle),
      trailing: selected
          ? Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary)
          : null,
      onTap: onTap,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}
