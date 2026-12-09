import 'package:shared_preferences/shared_preferences.dart';

import '../../data/db/app_database.dart';
import '../../data/repositories/drift_message_repository.dart';
import '../../data/sources/android_sms_source.dart';
import '../../data/sources/contacts_source.dart';
import '../../data/sources/sms_event_source.dart';
import '../../data/sources/sms_source.dart';
import '../../data/sync/incoming_sms_handler.dart';
import '../../data/sync/message_sync_service.dart';
import '../../domain/repositories/message_repository.dart';
import '../../domain/usecases/reclassify_messages_usecase.dart';
import '../config/app_feature_flags.dart';
import '../localization/locale_controller.dart';
import '../permissions/permission_service.dart';
import '../security/biometric_lock_controller.dart';
import '../services/category_order_service.dart';
import '../services/custom_rules_controller.dart';
import '../services/notifications_controller.dart';
import '../theme/theme_controller.dart';
import '../utils/demo_sms_cleaner.dart';

/// Lightweight dependency container for app-wide data services.
///
/// Centralizes lifecycle of the SQLite [AppDatabase], repositories, sync services,
/// and UI controllers prior to Riverpod integration in Phase 3.
class AppDependencies {
  AppDependencies._({
    required this.database,
    required this.messageRepository,
    required this.smsSource,
    required this.smsEventSource,
    required this.contactsSource,
    required this.syncService,
    required this.incomingSmsHandler,
    required this.themeController,
    required this.localeController,
    required this.biometricLockController,
    required this.notificationsController,
    required this.customRulesController,
    required this.reclassifyMessagesUseCase,
    required this.categoryOrderService,
  });

  static AppDependencies? _instance;

  /// Returns the shared [AppDependencies] singleton, creating it on demand.
  static AppDependencies get instance {
    return _instance ??= _createDefault();
  }

  /// Initializes [instance] and preloads persisted local preferences.
  static Future<AppDependencies> init() async {
    final deps = instance;
    await Future.wait([
      deps.themeController.load(),
      deps.localeController.load(),
      deps.biometricLockController.load(),
      deps.notificationsController.load(),
      deps.customRulesController.load(),
      deps.categoryOrderService.load(),
    ]);
    if (!AppFeatureFlags.enableDebugSmsSeeders) {
      await purgeAllDemoSmsData(deps.messageRepository);
    }
    return deps;
  }

  static AppDependencies _createDefault() {
    final database = AppDatabase();
    final messageRepository = DriftMessageRepository(database);
    const smsSource = AndroidSmsSource();
    final smsEventSource = AndroidSmsEventSource();
    const contactsSource = ContactsSource();
    final customRulesController = CustomRulesController();
    final reclassifyMessagesUseCase = ReclassifyMessagesUseCase(
      repository: messageRepository,
      contactNumbersLoader: contactsSource.getNormalizedNumbers,
    );
    final syncService = MessageSyncService(
      smsSource: smsSource,
      contactsSource: contactsSource,
      messageRepository: messageRepository,
      customRulesProvider: () => customRulesController.rules,
      reclassifyUseCase: reclassifyMessagesUseCase,
      preferencesProvider: SharedPreferences.getInstance,
      canReclassifyContacts: const PermissionService().hasRequiredPermissions,
    );
    final incomingSmsHandler = IncomingSmsHandler(
      eventSource: smsEventSource,
      syncService: syncService,
    );
    final themeController = ThemeController();
    final localeController = LocaleController();
    final biometricLockController = BiometricLockController();
    final notificationsController = NotificationsController();
    final categoryOrderService = CategoryOrderService();

    return AppDependencies._(
      database: database,
      messageRepository: messageRepository,
      smsSource: smsSource,
      smsEventSource: smsEventSource,
      contactsSource: contactsSource,
      syncService: syncService,
      incomingSmsHandler: incomingSmsHandler,
      themeController: themeController,
      localeController: localeController,
      biometricLockController: biometricLockController,
      notificationsController: notificationsController,
      customRulesController: customRulesController,
      reclassifyMessagesUseCase: reclassifyMessagesUseCase,
      categoryOrderService: categoryOrderService,
    );
  }

  final AppDatabase database;
  final IMessageRepository messageRepository;
  final SmsSource smsSource;
  final ISmsEventSource smsEventSource;
  final ContactsSource contactsSource;
  final MessageSyncService syncService;
  final IncomingSmsHandler incomingSmsHandler;
  final ThemeController themeController;
  final LocaleController localeController;
  final BiometricLockController biometricLockController;
  final NotificationsController notificationsController;
  final CustomRulesController customRulesController;
  final ReclassifyMessagesUseCase reclassifyMessagesUseCase;
  final CategoryOrderService categoryOrderService;
}
