# چیدا (chida / sms_manager)

An offline-first Persian & English Android SMS manager, financial insights tracker, active discount hub, and smart message organizer built with Flutter and Kotlin.

All classification, banking analytics, discount extraction, SQLite persistence, contact thread matching, and biometric/PIN locking run **100% locally on-device** with zero network or cloud dependency (`INTERNET` permission is absent from `AndroidManifest.xml`).

---

## Core Features

- **Smart Offline Classification (`MessageClassifier`):** Automatically classifies incoming & synced SMS across 12 folders (`contacts`, `unknown`, `bank`, `otp`, `promo`, `discount`, `order`, `bill`, `travel`, `government`, `operator`, `suspicious`), plus `recent` and `starred` virtual folders.
- **Custom Rules & Reclassification (`CustomRulesController`, `ReclassifyMessagesUseCase`):** User-defined priority-ordered rules (by sender, body keyword, or folder override) that supersede built-in rules and can re-evaluate stored history on demand.
- **Iranian Banking Insights (`InsightsPage`, `BankIdentifier`, `ComputeBankBalances`, `ComputeFinancialInsights`):**
  - Identifies major Iranian banks and extracts transaction type (`credit`/`debit`), card tail (`*1234`), amount, and post-transaction balance (`مانده`/`موجودی`) while filtering out non-transactional promo/BNPL alerts.
  - Displays all amounts consistently in **Toman**, per-bank multi-card latest balances, Shamsi (`JalaliDate`) presets (**Today**, Current Month, Last 3/6/12 Months) and custom date ranges, dual-SIM filtering, and monthly deposit/withdrawal cashflow charts.
- **Historical SMS Backfill (`MessageSyncService`):** Checkpointed backward sync imports up to **1 year** of `Inbox` and `Sent` messages automatically across runs, with an optional trigger on `InsightsPage` to load older (>1 year) messages on demand.
- **Active Discounts Hub (`DiscountsPage`, `DiscountOfferExtractor`, `DiscountExpiryParser`):** Dedicated bottom-navigation tab displaying active brand discount cards (food, transport, insurance, shopping, digital, other), one-tap promo code copy, and external link launching (`ExternalLinkLauncher`), while the Home folder retains full offer history (active + expired).
- **1-Tap OTP Copy & Contact Conversations (`OtpExtractor`, `ContactsPage`, `ContactChatPage`):** Extracts verification codes for one-tap ASCII clipboard copy, groups incoming/sent SMS threads by normalized phone number, supports pinning up to `2` conversations per folder (`IMessageRepository.maxPinnedPerCategory`), and links to the system dialer.
- **Root Exit Confirmation (`AppShell`, `showExitConfirmationDialog`):** Intercepts root back navigation across top-level tabs via `PopScope` and asks for explicit confirmation before calling `SystemNavigator.pop()`.
- **Privacy, Security & Silent Notifications:**
  - App/financial biometric lock (`BiometricLockScope.fullApp` or `BiometricLockScope.financialOnly`) with device credential fallback and salted 4-digit in-app PIN (`PinHasher`).
  - Incoming SMS notifications are **OFF by default** (`NotificationsController`, silent `SmsBroadcastReceiver` forwarding without foreground notification).
- **Bilingual RTL/LTR & Adaptive Theme:** Persian (`fa` RTL, default) and English (`en` LTR) localization (`AppLocalizations`), Light/Dark/System themes with Trust Navy palette, bundled `Vazirmatn` font, and reduced-motion-aware bottom navigation (`AppShell`).

---

## Architecture & Directory Structure

The Flutter codebase follows a layered Clean Architecture (`core` / `domain` / `data` / `features`) paired with native Android Kotlin channels:

```text
lib/
├── main.dart                         # App entry point & AppDependencies bootstrap
├── app.dart                          # SmsManagerApp root (theme, localization, router)
├── core/
│   ├── config/app_feature_flags.dart # Compile-time dev flags (enableDebugSmsSeeders)
│   ├── constants/app_constants.dart  # 14 category definitions & visual metadata
│   ├── di/app_dependencies.dart      # Dependency container & startup demo-data purge
│   ├── localization/                 # Persian/English strings & LocaleController
│   ├── permissions/                  # Runtime SMS, Contacts, Notification permissions
│   ├── router/app_router.dart        # GoRouter navigation & biometric route guards
│   ├── security/                     # BiometricAuthService, LockController, PinHasher
│   ├── services/                     # Category order, custom rules, notifications, link launcher
│   ├── theme/                        # Themes, semantic colors, bank palette, styles
│   └── utils/                        # Shamsi dates, currency, OTP, phone/text norms,
│                                     # demo_sms_cleaner & optional debug_*_seeder
├── domain/
│   ├── classifier/                   # MessageClassifier, BankIdentifier,
│   │                                 # DiscountOfferExtractor, DiscountExpiryParser
│   ├── entities/                     # MessageEntity, SmsEntity, CustomRule, insights models
│   ├── repositories/                 # IMessageRepository abstract contract
│   └── usecases/                     # BuildContactConversations, ComputeBankBalances,
│                                     # ComputeFinancialInsights, ReclassifyMessagesUseCase
├── data/
│   ├── db/                           # Drift SQLite schema (AppDatabase schema v3)
│   ├── repositories/                 # DriftMessageRepository (indexed reactive SQLite queries)
│   ├── sources/                      # AndroidSmsSource, ContactsSource, AndroidSmsEventSource
│   └── sync/                         # MessageSyncService & IncomingSmsHandler
└── features/                         # Splash, AppShell (+ exit_confirmation_dialog), Home,
                                      # RawInbox, Category, Contacts/Chat, Insights,
                                      # Discounts, Security, Settings

android/app/src/main/
├── AndroidManifest.xml               # Label "chida", permissions, receiver & service
└── kotlin/com/example/sms_manager/
    ├── MainActivity.kt               # MethodChannels (SMS queries, dialer, biometrics, prefs)
    ├── SmsBroadcastReceiver.kt       # Telephony.SMS_RECEIVED listener (silent-by-default)
    ├── SmsProcessingService.kt       # Short foreground service when notifications are ON
    ├── SmsCategoryHelper.kt          # Native rule/locale/notification prefs reader (synced with Dart)
    └── SmsEventBridge.kt             # EventChannel bridge to active Flutter engine
```

---

## Android Configuration & Permissions

- **Toolchain Versions:** Tested on Flutter `3.50.2` / Dart `3.14.2` (`sdk: ^3.12.2` in `pubspec.yaml`), Gradle wrapper `9.4.1-bin`, AGP `9.1.1`, Kotlin Gradle Plugin `2.4.10`, Java `17` compatibility.
- **Minimum SDK:** Android 10 (`minSdk = 29`) configured in `android/app/build.gradle.kts`.
- **Launcher Label:** `android:label="chida"` in `android/app/src/main/AndroidManifest.xml` with adaptive launcher icons in `mipmap-*`.
- **Declared Permissions (`AndroidManifest.xml`):**
  - `READ_SMS` & `RECEIVE_SMS` (`Permission.sms` — requested at startup on `SplashPage`)
  - `READ_CONTACTS` (`Permission.contacts` — requested at startup on `SplashPage`)
  - `POST_NOTIFICATIONS` (`Permission.notification` — requested only if user turns notifications ON in `SettingsPage`)
  - `FOREGROUND_SERVICE` (`shortService` — started only when notifications are enabled)
  - `USE_BIOMETRIC` (used only when biometric lock is enabled)
  - No `INTERNET` permission in `main` manifest.

---

## Development & Build Commands

**Prerequisites:** Flutter SDK (Dart `^3.12.2`), Android SDK (API 29+).

```bash
# Install packages
flutter pub get

# Regenerate Drift database code (if tables.dart / app_database.dart change)
dart run build_runner build --delete-conflicting-outputs

# Static analysis
flutter analyze

# Run verified unit and widget test suites
flutter test test/core test/data test/domain test/features

# Run on a connected Android device/emulator (debug tools OFF by default)
flutter run

# Run with synthetic QA SMS seeders re-enabled (debug builds only)
flutter run --dart-define=ENABLE_DEBUG_SMS_SEEDERS=true

# Build Debug / Release APK
flutter build apk --debug
flutter build apk --release
```

### Feature Flags & Synthetic Test Data

`AppFeatureFlags.enableDebugSmsSeeders` (`lib/core/config/app_feature_flags.dart`) defaults to `false` (and is always `false` in Release/Profile builds). When `false`:
- All `Icons.science_outlined` seeder menus (`InsightsPage`, `ContactsPage`, discount `CategoryPage`) and fallback `demoContactNames` are disabled.
- `AppDependencies.init()` executes `purgeAllDemoSmsData(...)` on startup to clean any leftover synthetic rows (`smsId` in `-999999..-700001`) without touching real Android SMS (`smsId > 0`).

---

## AI / Model Context & Knowledge Graph

For handing off tasks to another AI model or coding agent, see:
- [`AGENTS.md`](AGENTS.md) — Concise architectural contracts, invariants, Dart/Kotlin sync rules, and file navigation map.
- [`graphify-out/GRAPH_REPORT.md`](graphify-out/GRAPH_REPORT.md) — High-level knowledge graph summary, community hubs, god nodes, and cross-module bridges.
- [`graphify-out/wiki/index.md`](graphify-out/wiki/index.md) — Modular Wiki pages per community (best for targeted context or attaching specific modules in chat UIs).
- [`graphify-out/graph.json`](graphify-out/graph.json) — Full GraphRAG JSON for `graphify query` CLI or MCP server (`graphify-mcp`).

---

## Known Notes & Code Review Pointers

1. **Pre-release Packaging:** `android/app/build.gradle.kts` currently uses `applicationId = "com.example.sms_manager"` and debug signing for `release` builds; replace both before Play Store / public store distribution.
2. **History Sync & Fallback IDs:** `MessageSyncService` fetches new inbox/sent batches (`batchLimit = 500` newest queries on `MainActivity.kt` via `ORDER BY date DESC LIMIT $limit`) plus checkpointed 1-year backward history backfill (`history_one_year_done_v1` / `history_full_done_v1`). `_resolveIncomingSmsId` assigns a negative `-millis` fallback ID if Android's SMS provider hasn't indexed a newly arrived SMS yet.
3. **Dual-SIM Subscription Mapping:** `READ_PHONE_STATE` is not declared in `AndroidManifest.xml`, so `MainActivity.getSimSlotMap()` catches `SecurityException` and falls back to raw `subId`.
4. **Placeholder Features & Smoke Test:**
   - The Backup item in `SettingsPage` displays a "Coming Soon" (`comingSoonBadge`) placeholder.
   - `test/widget_test.dart` is the unmodified `flutter create` smoke test (`SmsManagerApp()` without mocked dependencies/timers); run `flutter test test/core test/data test/domain test/features` for the active test suite (`92` passing tests across `core`, `data`, `domain`, and `features`).
