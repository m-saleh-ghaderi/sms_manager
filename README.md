# چیدا (chida / sms_manager)

An offline-first Persian & English Android SMS manager, financial insights tracker, and smart message organizer built with Flutter and Kotlin.

All classification, banking analytics, SQLite persistence, contact thread matching, and biometric/PIN locking run **100% locally on-device** with zero network or cloud dependency (`INTERNET` permission is absent from `AndroidManifest.xml`).

---

## Core Features

- **Smart Offline Classification (`MessageClassifier`):** Automatically classifies incoming & synced SMS across 12 folders (`contacts`, `unknown`, `bank`, `otp`, `promo`, `discount`, `order`, `bill`, `travel`, `government`, `operator`, `suspicious`), plus `recent` and `starred` virtual folders.
- **Custom Rules & Reclassification (`CustomRulesController`, `ReclassifyMessagesUseCase`):** User-defined priority-ordered rules (by sender, body keyword, or folder override) that supersede built-in rules and can re-evaluate stored history on demand.
- **Iranian Banking Insights (`InsightsPage`, `BankIdentifier`, `ComputeBankBalances`, `ComputeFinancialInsights`):**
  - Identifies major Iranian banks and extracts transaction type (`credit`/`debit`), card tail (`*1234`), amount, and post-transaction balance (`مانده`/`موجودی`).
  - Displays all amounts consistently in **Toman**, per-bank multi-card latest balances, Shamsi (`JalaliDate`) presets and custom date ranges, dual-SIM filtering, and monthly deposit/withdrawal cashflow charts.
- **1-Tap OTP & Discount Expiry Tracking (`OtpExtractor`, `DiscountExpiryParser`):** Extracts verification codes for one-tap ASCII clipboard copy and parses Jalali/relative expiration deadlines on discount SMS (`all`, `active`, `expired`).
- **Two-Way Contact Conversations (`ContactsPage`, `ContactChatPage`):** Groups incoming and sent SMS threads by normalized phone number, resolves device contacts, supports pinning up to `2` conversations (`IMessageRepository.maxPinnedPerCategory`), and links to the system dialer.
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
│   ├── services/                     # Category order, custom rules, notifications
│   ├── theme/                        # Themes, semantic colors, bank palette, styles
│   └── utils/                        # Shamsi dates, currency, OTP, phone/text norms,
│                                     # demo_sms_cleaner & optional debug_*_seeder
├── domain/
│   ├── classifier/                   # MessageClassifier, BankIdentifier, DiscountExpiryParser
│   ├── entities/                     # MessageEntity, SmsEntity, CustomRule, insights models
│   ├── repositories/                 # IMessageRepository abstract contract
│   └── usecases/                     # BuildContactConversations, ComputeBankBalances,
│                                     # ComputeFinancialInsights, ReclassifyMessagesUseCase
├── data/
│   ├── db/                           # Drift SQLite schema (AppDatabase schema v3)
│   ├── repositories/                 # DriftMessageRepository (indexed reactive SQLite queries)
│   ├── sources/                      # AndroidSmsSource, ContactsSource, AndroidSmsEventSource
│   └── sync/                         # MessageSyncService & IncomingSmsHandler
└── features/                         # Splash, AppShell, Home, RawInbox, Category,
                                      # Contacts/Chat, Insights, Security, Settings

android/app/src/main/
├── AndroidManifest.xml               # Label "chida", permissions, receiver & service
└── kotlin/com/example/sms_manager/
    ├── MainActivity.kt               # MethodChannels (SMS queries, dialer, biometrics, prefs)
    ├── SmsBroadcastReceiver.kt       # Telephony.SMS_RECEIVED listener (silent-by-default)
    ├── SmsProcessingService.kt       # Short foreground service when notifications are ON
    ├── SmsCategoryHelper.kt          # Native rule/locale/notification prefs reader
    └── SmsEventBridge.kt             # EventChannel bridge to active Flutter engine
```

---

## Android Configuration & Permissions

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

**Prerequisites:** Flutter SDK with Dart `^3.12.2`, Android SDK (API 29+).

```bash
# Install packages
flutter pub get

# Regenerate Drift database code (if tables.dart / app_database.dart change)
dart run build_runner build --delete-conflicting-outputs

# Static analysis
dart analyze

# Run verified unit and widget test suites
flutter test test/core test/data test/domain test/features

# Run on a connected Android device/emulator (debug tools OFF by default)
flutter run

# Run with synthetic QA SMS seeders re-enabled (debug builds only)
flutter run --dart-define=ENABLE_DEBUG_SMS_SEEDERS=true

# Build universal Release APK -> build/app/outputs/flutter-apk/app-release.apk
flutter build apk --release
```

### Feature Flags & Synthetic Test Data

`AppFeatureFlags.enableDebugSmsSeeders` (`lib/core/config/app_feature_flags.dart`) defaults to `false` (and is always `false` in Release/Profile builds). When `false`:
- All `Icons.science_outlined` seeder menus (`InsightsPage`, `ContactsPage`, discount `CategoryPage`) and fallback `demoContactNames` are disabled.
- `AppDependencies.init()` executes `purgeAllDemoSmsData(...)` on startup to clean any leftover synthetic rows (`smsId` in `-999999..-700001`) without touching real Android SMS (`smsId > 0`).

---

## Known Notes & Code Review Pointers

1. **Pre-release Packaging:** `android/app/build.gradle.kts` currently uses `applicationId = "com.example.sms_manager"` and debug signing for `release` builds; replace both before Play Store / public store distribution.
2. **Initial Sync Cap & Fallback IDs:** `MessageSyncService.syncInbox` defaults to `batchLimit = 500` newest inbox/sent messages (`MainActivity.kt` queries `ORDER BY date DESC LIMIT $limit`), and `_resolveIncomingSmsId` assigns a negative `-millis` fallback ID if Android's SMS provider hasn't indexed a newly arrived SMS yet (not purged by subsequent `syncInbox()` calls).
3. **Dual-SIM Subscription Mapping:** `READ_PHONE_STATE` is not declared in `AndroidManifest.xml`, so `MainActivity.getSimSlotMap()` catches `SecurityException` and falls back to raw `subId`.
4. **Placeholder Features & Smoke Test:**
   - The Backup item in `SettingsPage` displays a "Coming Soon" (`comingSoonBadge`) placeholder.
   - `test/widget_test.dart` is the unmodified `flutter create` smoke test and fails under `TestWidgetsFlutterBinding` timer invariants; use `flutter test test/core test/data test/domain test/features` for the active test suite (`56` passing tests across `core`, `data`, `domain`, and `features`).
