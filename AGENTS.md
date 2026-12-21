# AGENTS.md — Handoff & Engineering Guide for `chida` (`sms_manager`)

This document is the primary onboarding & architectural contract for any LLM or coding assistant working on **chida** (`sms_manager`). Read this first before planning or modifying code.

---

## 1. Non-Negotiable Product & Architecture Invariants

1. **100% Offline & Privacy-First:**
   - Never add `INTERNET` permission or cloud/analytics SDKs to `android/app/src/main/AndroidManifest.xml` or `pubspec.yaml`.
   - Keep `enableDebugSmsSeeders` (`lib/core/config/app_feature_flags.dart`) `false` by default; release/profile builds must never emit or display synthetic test SMS (`smsId` in `-999999..-700001`).
2. **Clean Architecture Layering:**
   - `lib/features/**` (Presentation) -> depends on `lib/domain/**` and `lib/core/**`. Do **not** import Drift (`data/db/`) or `MethodChannel` directly inside UI widgets; use `IMessageRepository` (`lib/domain/repositories/message_repository.dart`) and `AppDependencies` (`lib/core/di/app_dependencies.dart`).
   - `lib/domain/**` -> pure Dart business logic (entities, classifiers, repository interfaces, use cases). Zero Flutter Material/UI imports except `@immutable`/foundation annotations where already present.
   - `lib/data/**` -> Drift SQLite (`AppDatabase` v3 in `lib/data/db/`), Android platform channel adapters (`data/sources/`), and `MessageSyncService` / `IncomingSmsHandler`.
3. **Dart <-> Android Kotlin Synchronization (CRITICAL):**
   - `lib/domain/classifier/message_classifier.dart` and `android/app/src/main/kotlin/com/example/sms_manager/SmsCategoryHelper.kt` mirror classification rules so background incoming SMS notifications match in-app categorization. Any change to bank lists, classifier keywords, promo/`لغو11` guards, OTP rules, or rule precedence must stay aligned in **both** files.
   - Incoming SMS notifications are **OFF by default** (`NotificationsController` + `SmsBroadcastReceiver.kt`). Do not alter default notification behavior to noisy/enabled.
4. **Routing & Navigation Rules (`AppRouter` + `AppShell`):**
   - Top-level tabs (`/home`, `/insights`, `/discounts`, `/settings`) live inside `ShellRoute` (`lib/features/shell/presentation/pages/app_shell.dart`) and switch via `context.go(...)`.
   - `AppShell` wraps its `Scaffold` in `PopScope(canPop: false)` and calls `showExitConfirmationDialog(context)` before `SystemNavigator.pop()`.
   - Therefore, any modal dialog or bottom sheet opened from a tab **must** push onto the root navigator (`showDialog(..., useRootNavigator: true)` / `showModalBottomSheet(..., useRootNavigator: true)`), and full-screen detail routes (`/category/:id`, `/contacts/chat`, `/inbox`, `/settings/rules`) must sit **outside** `ShellRoute` in `lib/core/router/app_router.dart` so Back pops them cleanly without triggering the exit dialog.
5. **Localization, Calendar, Currency & Theme:**
   - All user-visible strings belong in `lib/core/localization/app_localizations.dart` with both Persian (`fa`, RTL default) and English (`en`, LTR) getters.
   - Always use `JalaliDate` (`lib/core/utils/jalali_date.dart`) for calendar display and Insights presets (`InsightsTimeFilter`), never Gregorian UI dates.
   - Banking Insights amounts are displayed in **Toman** (`CurrencyFormatter`), while raw Persian/English bank SMS parsing handles both Rial and Toman internally.
   - UI must follow `AppTheme.light` / `AppTheme.dark` (`Trust Navy` palette + `AppSemanticColors`) and `AppSemanticColors.motionDuration` for reduced-motion support.
6. **Biometric / Privacy Lock & Pinning:**
   - Financial screens (`/insights` and `/category/bank`) are gated by `BiometricFinancialGate`, and full-app lock uses `BiometricLockScreen` (`PopScope(canPop: false)`).
   - Folder/conversation pinning is capped at `IMessageRepository.maxPinnedPerCategory` (`2`).

---

## 2. Key Entry Points & Files by Task Area

| Area | Primary Files to Read |
| :--- | :--- |
| **App Bootstrap & DI** | `lib/main.dart`, `lib/app.dart`, `lib/core/di/app_dependencies.dart`, `lib/core/config/app_feature_flags.dart` |
| **Navigation & Exit Dialog** | `lib/core/router/app_router.dart`, `lib/features/shell/presentation/pages/app_shell.dart`, `lib/features/shell/presentation/widgets/exit_confirmation_dialog.dart` |
| **Theme & Localization** | `lib/core/theme/app_theme.dart`, `lib/core/theme/app_colors.dart`, `lib/core/theme/app_semantic_colors.dart`, `lib/core/localization/app_localizations.dart` |
| **Database & Repository** | `lib/domain/repositories/message_repository.dart`, `lib/data/db/tables.dart`, `lib/data/db/app_database.dart`, `lib/data/repositories/drift_message_repository.dart` |
| **SMS Sync & Native Android** | `lib/data/sync/message_sync_service.dart`, `lib/data/sync/incoming_sms_handler.dart`, `lib/data/sources/android_sms_source.dart`, `android/app/src/main/kotlin/com/example/sms_manager/MainActivity.kt`, `SmsBroadcastReceiver.kt`, `SmsCategoryHelper.kt` |
| **Classifier & Rules** | `lib/domain/classifier/message_classifier.dart`, `bank_identifier.dart`, `lib/domain/usecases/reclassify_messages_usecase.dart`, `lib/core/services/custom_rules_controller.dart` |
| **Financial Insights** | `lib/domain/entities/financial_insights.dart`, `lib/domain/usecases/compute_bank_balances.dart`, `compute_financial_insights.dart`, `lib/features/insights/presentation/pages/insights_page.dart` |
| **Discounts Hub** | `lib/domain/classifier/discount_offer_extractor.dart`, `discount_expiry_parser.dart`, `lib/features/discounts/presentation/pages/discounts_page.dart`, `discount_offer_card.dart` |
| **Contacts & Category Views** | `lib/features/contacts/presentation/pages/contacts_page.dart`, `contact_chat_page.dart`, `lib/features/category/presentation/pages/category_page.dart`, `lib/features/inbox/presentation/widgets/message_detail_sheet.dart` |
| **Security & Settings** | `lib/core/security/biometric_lock_controller.dart`, `biometric_auth_service.dart`, `lib/features/security/presentation/pages/biometric_lock_screen.dart`, `lib/features/settings/presentation/pages/settings_page.dart` |

---

## 3. Build, Test & Verification Commands

- **Toolchain:** Flutter `3.50.2` (Dart `^3.12.2`), Gradle `9.4.1-bin`, AGP `9.1.1`, Kotlin `2.4.10`, Android `minSdk = 29`.
- **Static analysis:**
  ```bash
  flutter analyze
  ```
  *(Note: Flutter 3.47+ logs deprecation info for `package:flutter/material.dart`, `GlobalMaterialLocalizations`, and `GlobalCupertinoLocalizations`; ensure 0 errors and 0 new warnings.)*
- **Run full verified test suite (`92` tests):**
  ```bash
  flutter test test/core test/data test/domain test/features
  ```
  *(Avoid `test/widget_test.dart` which is the default empty template smoke test.)*
- **Regenerate Drift code (only if `tables.dart` or `app_database.dart` changes):**
  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```
- **Build APKs:**
  ```bash
  flutter build apk --debug
  flutter build apk --release
  ```

---

## 4. Recommended Workflow for Using Another Model (e.g. Gemini Windows App)

Because `graphify-out/graph.json` (~2 MB) and `graph.html` (~2 MB) are too large to paste cleanly into a desktop chat window:
- **Always attach first (lightweight core pack):**
  1. `AGENTS.md` (this file — contracts, file map, invariants)
  2. `README.md` (feature & build overview)
  3. `graphify-out/GRAPH_REPORT.md` (hubs, communities, god nodes)
  4. `graphify-out/wiki/index.md` (table of contents to modular per-community Wiki docs)
- **Then attach per task:**
  - Only the relevant topic article(s) inside `graphify-out/wiki/*.md` plus the 2–5 actual `.dart` / `.kt` source files for the feature you want implemented.
- **If the model/agent runs directly inside the repo terminal or via MCP:**
  - Point it to `graphify query "<question>"` or the local `graphify-mcp` server (`graphify-out/graph.json`), and ask it to run `graphify update .` after editing code.
