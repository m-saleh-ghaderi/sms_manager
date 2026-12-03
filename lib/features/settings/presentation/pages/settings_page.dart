import 'package:flutter/material.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/locale_controller.dart';
import '../../../../core/theme/theme_controller.dart';

/// Settings page: app preferences, language, theme customization, and backup.
///
/// Tab 3 of the bottom navigation shell.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.themeController,
    this.localeController,
  });

  final ThemeController? themeController;
  final LocaleController? localeController;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final ThemeController _themeController;
  late final LocaleController _localeController;
  bool _notificationsEnabled = true;
  bool _biometricLock = false;

  @override
  void initState() {
    super.initState();
    _themeController =
        widget.themeController ?? AppDependencies.instance.themeController;
    _localeController =
        widget.localeController ?? AppDependencies.instance.localeController;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final platformBrightness = MediaQuery.platformBrightnessOf(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
      ),
      body: ListView(
        children: [
          // App Header Card
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.mark_chat_read_rounded,
                    size: 32,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.appName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.appVersionOffline,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),

          // Section 1: Appearance & Display
          _SectionHeader(title: l10n.sectionAppearance),
          ListenableBuilder(
            listenable: _themeController,
            builder: (context, _) {
              final currentMode = _themeController.themeMode;
              final isDark = _themeController.isDarkActive(platformBrightness);

              return Column(
                children: [
                  ListTile(
                    leading: Icon(_themeModeIcon(currentMode)),
                    title: Text(l10n.themeSettingTitle),
                    subtitle: Text(l10n.themeModeLabel(currentMode)),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
                    onTap: _showThemePickerSheet,
                  ),
                  SwitchListTile(
                    secondary: Icon(
                      isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_outlined,
                    ),
                    title: Text(l10n.darkModeSwitchTitle),
                    subtitle: Text(
                      isDark ? l10n.darkModeEnabled : l10n.darkModeDisabled,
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
          ListenableBuilder(
            listenable: _localeController,
            builder: (context, _) => ListTile(
              leading: const Icon(Icons.language_rounded),
              title: Text(l10n.languageSettingTitle),
              subtitle: Text(l10n.currentLanguageName),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
              onTap: _showLanguagePickerSheet,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.font_download_outlined),
            title: Text(l10n.fontSettingTitle),
            subtitle: Text(l10n.fontSettingSubtitle),
          ),

          // Section 2: Security & Privacy
          _SectionHeader(title: l10n.sectionSecurity),
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint_rounded),
            title: Text(l10n.biometricTitle),
            subtitle: Text(l10n.biometricSubtitle),
            value: _biometricLock,
            onChanged: (val) {
              setState(() => _biometricLock = val);
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: Text(l10n.notificationsTitle),
            subtitle: Text(l10n.notificationsSubtitle),
            value: _notificationsEnabled,
            onChanged: (val) {
              setState(() => _notificationsEnabled = val);
            },
          ),

          // Section 3: Data & Classification
          _SectionHeader(title: l10n.sectionData),
          ListTile(
            leading: const Icon(Icons.rule_rounded),
            title: Text(l10n.customRulesTitle),
            subtitle: Text(l10n.customRulesSubtitle),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.sync_rounded),
            title: Text(l10n.reclassifyTitle),
            subtitle: Text(l10n.reclassifySubtitle),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.phaseTwoNotice)),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(l10n.backupTitle),
            subtitle: Text(l10n.backupSubtitle),
            onTap: () {},
          ),

          const Divider(),
          // About Section
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: Text(l10n.aboutTitle),
            subtitle: Text(l10n.aboutSubtitle),
          ),
          const SizedBox(height: 24),
        ],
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }
}
