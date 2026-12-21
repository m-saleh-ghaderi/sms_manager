import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/category/presentation/pages/category_page.dart';
import '../../features/contacts/presentation/pages/contact_chat_page.dart';
import '../../features/contacts/presentation/pages/contacts_page.dart';
import '../../features/discounts/presentation/pages/discounts_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/inbox/presentation/pages/raw_inbox_page.dart';
import '../../features/insights/presentation/pages/insights_page.dart';
import '../../features/security/presentation/pages/biometric_lock_screen.dart';
import '../../features/settings/presentation/pages/custom_rules_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/shell/presentation/pages/app_shell.dart';
import '../../features/splash/presentation/pages/splash_page.dart';
import '../di/app_dependencies.dart';
import '../localization/app_localizations.dart';
import '../security/biometric_lock_controller.dart';

/// Centralized routing configuration using go_router.
///
/// Route structure:
/// - `/splash`          → Splash & Loading screen with automatic permission check
/// - `/home`            → Home page with category grid  (ShellRoute)
/// - `/insights`        → Financial insights page       (ShellRoute)
/// - `/settings`        → Settings page                 (ShellRoute)
/// - `/inbox`           → Live SMS Inbox reader (raw messages from Android)
/// - `/category/:id`    → Category detail (full-screen, outside shell)
///
/// The [ShellRoute] wraps the bottom navigation tabs so the
/// [NavigationBar] persists across tab switches.
abstract final class AppRouter {
  // Route path constants (Single Source of Truth)
  static const String splashPath = '/splash';
  static const String lockPath = '/lock';
  static const String homePath = '/home';
  static const String insightsPath = '/insights';
  static const String discountsPath = '/discounts';
  static const String settingsPath = '/settings';
  static const String customRulesPath = '/settings/rules';
  static const String inboxPath = '/inbox';
  static const String categoryPath = '/category/:id';
  static const String contactChatPath = '/contacts/chat';

  /// Builds the category detail path for a given [categoryId].
  static String categoryDetailPath(String categoryId) =>
      '/category/$categoryId';

  /// Builds the contact chat path for [normalizedAddress].
  static String contactChatUri({
    required String normalizedAddress,
    String? displayName,
    String? rawAddress,
    int? simSlot,
  }) {
    return Uri(
      path: contactChatPath,
      queryParameters: {
        'address': normalizedAddress,
        if (displayName != null && displayName.isNotEmpty) 'name': displayName,
        if (rawAddress != null && rawAddress.isNotEmpty) 'raw': rawAddress,
        if (simSlot != null) 'sim': '$simSlot',
      },
    ).toString();
  }

  /// Creates a [GoRouter] instance wired to [lockController] so biometric lock
  /// guards protect either the full app or financial sections cleanly.
  static GoRouter createRouter({
    BiometricLockController? lockController,
    String initialLocation = splashPath,
    bool autoPromptLock = true,
    @visibleForTesting WidgetBuilder? homeBuilder,
  }) {
    final activeLock =
        lockController ?? AppDependencies.instance.biometricLockController;

    return GoRouter(
      initialLocation: initialLocation,
      refreshListenable: activeLock,
      redirect: (context, state) {
        final location = state.matchedLocation;
        if (location == splashPath) return null;

        if (activeLock.isAppLocked) {
          if (location == lockPath) return null;
          final currentUri = state.uri.toString();
          final returnTo =
              (currentUri.startsWith(lockPath) || currentUri == splashPath)
                  ? homePath
                  : currentUri;
          return Uri(
            path: lockPath,
            queryParameters: {'from': returnTo},
          ).toString();
        }

        if (location == lockPath) {
          final from = state.uri.queryParameters['from'];
          if (from != null &&
              from.isNotEmpty &&
              !from.startsWith(lockPath) &&
              from != splashPath) {
            return from;
          }
          return homePath;
        }

        return null;
      },
      routes: [
        // ── Splash Screen (outside shell) ──
        GoRoute(
          path: splashPath,
          builder: (context, state) => const SplashPage(),
        ),

        // ── Biometric / PIN Lock Screen (outside shell) ──
        GoRoute(
          path: lockPath,
          builder: (context, state) => BiometricLockScreen(
            lockController: activeLock,
            autoPrompt: autoPromptLock,
          ),
        ),

        // ── Custom Classification Rules Screen (outside shell) ──
        GoRoute(
          path: customRulesPath,
          builder: (context, state) => const CustomRulesPage(),
        ),

        // ── Live SMS Inbox Reader (outside shell) ──
        GoRoute(
          path: inboxPath,
          builder: (context, state) {
            final sim = state.uri.queryParameters['sim'];
            return BiometricFinancialGate(
              lockController: activeLock,
              showAppBarBack: true,
              title: context.l10n.rawInboxTitle,
              autoPrompt: autoPromptLock,
              child: RawInboxPage(
                initialSimFilter: sim != null ? int.tryParse(sim) : null,
              ),
            );
          },
        ),

        // ── Main app shell with bottom navigation ──
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(
              path: homePath,
              pageBuilder: (context, state) => NoTransitionPage(
                child: homeBuilder != null
                    ? homeBuilder(context)
                    : const HomePage(),
              ),
            ),
            GoRoute(
              path: insightsPath,
              pageBuilder: (context, state) => NoTransitionPage(
                child: BiometricFinancialGate(
                  lockController: activeLock,
                  title: context.l10n.insightsTitle,
                  autoPrompt: autoPromptLock,
                  child: const InsightsPage(),
                ),
              ),
            ),
            GoRoute(
              path: discountsPath,
              pageBuilder: (context, state) => const NoTransitionPage(
                child: DiscountsPage(),
              ),
            ),
            GoRoute(
              path: settingsPath,
              pageBuilder: (context, state) => NoTransitionPage(
                child: SettingsPage(
                  biometricLockController: activeLock,
                ),
              ),
            ),
          ],
        ),

        // ── Category detail (full-screen, outside shell) ──
        GoRoute(
          path: categoryPath,
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            final sim = state.uri.queryParameters['sim'];
            final initialSim = sim != null ? int.tryParse(sim) : null;
            if (id == 'contacts') {
              return ContactsPage(initialSimFilter: initialSim);
            }
            final page = CategoryPage(
              categoryId: id,
              initialSimFilter: initialSim,
            );
            if (id == 'bank') {
              return BiometricFinancialGate(
                lockController: activeLock,
                showAppBarBack: true,
                title: context.l10n.categoryName('bank'),
                autoPrompt: autoPromptLock,
                child: page,
              );
            }
            return page;
          },
        ),

        // ── Contact chat history screen (outside shell) ──
        GoRoute(
          path: contactChatPath,
          builder: (context, state) {
            final params = state.uri.queryParameters;
            final sim = params['sim'];
            return ContactChatPage(
              normalizedAddress: params['address'] ?? '',
              displayName: params['name'],
              rawAddress: params['raw'],
              initialSimFilter: sim != null ? int.tryParse(sim) : null,
            );
          },
        ),
      ],
    );
  }

  /// The main router instance.
  static final GoRouter router = createRouter();
}
