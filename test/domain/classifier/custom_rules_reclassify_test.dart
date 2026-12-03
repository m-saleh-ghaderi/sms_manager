import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/services/custom_rules_controller.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/domain/classifier/message_classifier.dart';
import 'package:sms_manager/domain/entities/custom_rule.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/domain/usecases/reclassify_messages_usecase.dart';
import 'package:sms_manager/features/inbox/presentation/widgets/message_detail_sheet.dart';
import 'package:sms_manager/features/settings/presentation/pages/custom_rules_page.dart';

class _InMemoryRuleRepository implements IMessageRepository {
  _InMemoryRuleRepository(List<MessageEntity> initial)
      : _messages = List<MessageEntity>.from(initial);

  final List<MessageEntity> _messages;
  final List<({int smsId, String category, bool userOverride})> categoryUpdates =
      [];

  List<MessageEntity> get currentMessages => List.unmodifiable(_messages);

  @override
  Future<List<MessageEntity>> getAllMessagesForReclassification() async =>
      List<MessageEntity>.from(_messages);

  @override
  Future<void> applyReclassificationBatch(List<MessageEntity> updated) async {
    for (final next in updated) {
      final idx = _messages.indexWhere((m) => m.smsId == next.smsId);
      if (idx != -1) {
        _messages[idx] = next;
      }
    }
  }

  @override
  Future<void> updateCategory(
    int smsId,
    String categoryId, {
    bool userOverride = true,
  }) async {
    categoryUpdates.add((
      smsId: smsId,
      category: categoryId,
      userOverride: userOverride,
    ));
    final idx = _messages.indexWhere((m) => m.smsId == smsId);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(
        primaryCategory: categoryId,
        userOverride: userOverride,
      );
    }
  }

  @override
  Future<void> markAsRead(int smsId) async {}

  @override
  Future<bool> togglePinned(int smsId, bool isPinned) async => true;

  @override
  Future<void> toggleStarred(int smsId, bool isStarred) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CustomRule matching & normalization', () {
    test('parseKeywords splits Persian/ASCII commas and deduplicates', () {
      final parsed = CustomRule.parseKeywords('فاکتور، کد پیگیری , order\nفاکتور');
      expect(parsed, ['فاکتور', 'کد پیگیری', 'order']);
    });

    test('matches Persian Arabic variations and prevents short code collision on mobiles', () {
      final shortCodeRule = CustomRule(
        id: 'r1',
        matchMode: CustomRuleMatchMode.senderOnly,
        senderPattern: '1000',
        targetCategoryId: 'order',
        createdAt: DateTime(2026),
      );

      expect(
        shortCodeRule.matches(
          address: '100085',
          normalizedAddress: '100085',
          body: 'بسته ارسال شد',
          isContact: false,
        ),
        isTrue,
      );

      // Personal mobile number containing "1000" must NOT be caught by short-code rule.
      expect(
        shortCodeRule.matches(
          address: '09121000456',
          normalizedAddress: '09121000456',
          body: 'سلام',
          isContact: false,
        ),
        isFalse,
      );

      final keywordRule = CustomRule(
        id: 'r2',
        matchMode: CustomRuleMatchMode.keywordOnly,
        keywords: const ['پی‌گیری', 'کد مرسوله'],
        targetCategoryId: 'order',
        createdAt: DateTime(2026),
      );

      // Matches Arabic ي/ك and missing ZWNJ.
      expect(
        keywordRule.matches(
          address: '500020',
          normalizedAddress: '500020',
          body: 'وضعيت پيگيري بسته شما',
          isContact: false,
        ),
        isTrue,
      );
    });

    test('respects applyToContacts flag for saved contacts', () {
      final defaultRule = CustomRule(
        id: 'r3',
        matchMode: CustomRuleMatchMode.keywordOnly,
        keywords: const ['اجاره'],
        targetCategoryId: 'bill',
        applyToContacts: false,
        createdAt: DateTime(2026),
      );
      expect(
        defaultRule.matches(
          address: '09120000001',
          normalizedAddress: '09120000001',
          body: 'مبلغ اجاره ماهانه',
          isContact: true,
        ),
        isFalse,
      );

      final contactRule = defaultRule.copyWith(applyToContacts: true);
      expect(
        contactRule.matches(
          address: '09120000001',
          normalizedAddress: '09120000001',
          body: 'مبلغ اجاره ماهانه',
          isContact: true,
        ),
        isTrue,
      );
    });
  });

  group('MessageClassifier + CustomRules', () {
    const classifier = MessageClassifier();

    test('custom rules take priority over built-in classifier and extract bank metadata when target is bank', () {
      final rules = [
        CustomRule(
          id: 'force_bank',
          matchMode: CustomRuleMatchMode.senderOnly,
          senderPattern: '5000999',
          targetCategoryId: 'bank',
          createdAt: DateTime(2026),
        ),
      ];

      final res = classifier.classify(
        body: 'بلوبانک: 250,000 ریال کم شد مانده 1,000,000 ریال',
        senderAddress: '5000999',
        customRules: rules,
      );

      expect(res.categoryId, 'bank');
      expect(res.matchedCustomRuleId, 'force_bank');
      expect(res.amountRial, 250000);
      expect(res.balanceRial, 1000000);
      expect(res.bankName, 'بلوبانک');
    });
  });

  group('CustomRulesController', () {
    const channel = MethodChannel('com.example.sms_manager/sms_rules_test');
    final recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('persists add, toggle, reorder, delete and notifies Android', () async {
      final controller = CustomRulesController(channel: channel);
      await controller.load();
      expect(controller.rules, isEmpty);

      final r1 = CustomRule(
        id: '1',
        matchMode: CustomRuleMatchMode.senderOnly,
        senderPattern: '30001',
        targetCategoryId: 'bill',
        createdAt: DateTime(2026),
      );
      final r2 = CustomRule(
        id: '2',
        matchMode: CustomRuleMatchMode.keywordOnly,
        keywords: const ['اسنپ'],
        targetCategoryId: 'order',
        createdAt: DateTime(2026),
      );

      await controller.addRule(r1);
      await controller.addRule(r2);
      expect(controller.rules.map((r) => r.id).toList(), ['1', '2']);
      expect(recordedCalls.last.method, 'setCustomRules');

      await controller.reorderRules(1, 0);
      expect(controller.rules.map((r) => r.id).toList(), ['2', '1']);

      await controller.toggleRule('1', false);
      expect(controller.activeCount, 1);

      final reloaded = CustomRulesController(channel: channel);
      await reloaded.load();
      expect(reloaded.rules.map((r) => r.id).toList(), ['2', '1']);
      expect(reloaded.activeCount, 1);

      await reloaded.deleteRule('2');
      expect(reloaded.rules.map((r) => r.id).toList(), ['1']);
    });
  });

  group('ReclassifyMessagesUseCase with Drift SQLite', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('preview and execute apply custom rules, preserve manual overrides, and trim excess pins > 2', () async {
      final base = DateTime(2026, 12, 1, 10);
      await repo.upsertMessages([
        // Two pinned messages already in 'bill'
        MessageEntity(
          smsId: 1,
          address: '10001',
          normalizedAddress: '10001',
          body: 'قبض برق صادر شد',
          date: base,
          isRead: true,
          primaryCategory: 'bill',
          isPinned: true,
        ),
        MessageEntity(
          smsId: 2,
          address: '10002',
          normalizedAddress: '10002',
          body: 'قبض گاز صادر شد',
          date: base.add(const Duration(hours: 1)),
          isRead: true,
          primaryCategory: 'bill',
          isPinned: true,
        ),
        // Message 3 is pinned in 'unknown' and will be moved to 'bill' by custom rule
        MessageEntity(
          smsId: 3,
          address: '300077',
          normalizedAddress: '300077',
          body: 'اعلام هزینه شارژ ساختمان',
          date: base.add(const Duration(hours: 2)),
          isRead: false,
          primaryCategory: 'unknown',
          isPinned: true,
        ),
        // Message 4 has manual override -> must NOT move even though rule matches
        MessageEntity(
          smsId: 4,
          address: '300077',
          normalizedAddress: '300077',
          body: 'اطلاعیه ویژه',
          date: base.add(const Duration(hours: 3)),
          isRead: true,
          primaryCategory: 'travel',
          userOverride: true,
        ),
        // Message 5 moved out of 'bank' -> bank metadata must be cleared
        MessageEntity(
          smsId: 5,
          address: '500088',
          normalizedAddress: '500088',
          body: 'وام فوری ۵۰ میلیون تومانی',
          date: base.add(const Duration(hours: 4)),
          isRead: false,
          primaryCategory: 'bank',
          amountRial: 500000000,
          bankName: 'بانک ملت',
        ),
      ]);

      final rules = [
        CustomRule(
          id: 'rule_bill',
          matchMode: CustomRuleMatchMode.senderOnly,
          senderPattern: '300077',
          targetCategoryId: 'bill',
          createdAt: base,
        ),
        CustomRule(
          id: 'rule_loan_promo',
          matchMode: CustomRuleMatchMode.keywordOnly,
          keywords: const ['وام فوری'],
          targetCategoryId: 'promo',
          createdAt: base,
        ),
      ];

      final useCase = ReclassifyMessagesUseCase(repository: repo);

      final preview = await useCase.preview(customRules: rules);
      expect(preview.totalScanned, 5);
      expect(preview.movedCount, 2); // smsId 3 -> bill, smsId 5 -> promo
      expect(preview.matchedByCustomRuleCount, 2);
      expect(preview.skippedManualCount, 1); // smsId 4 preserved

      // Ensure dry-run did not modify DB.
      final beforeExec = await repo.getAllMessagesForReclassification();
      expect(
        beforeExec.firstWhere((m) => m.smsId == 3).primaryCategory,
        'unknown',
      );

      final executed = await useCase.execute(customRules: rules);
      expect(executed.movedCount, 2);

      final afterExec = await repo.getAllMessagesForReclassification();
      final msg3 = afterExec.firstWhere((m) => m.smsId == 3);
      final msg4 = afterExec.firstWhere((m) => m.smsId == 4);
      final msg5 = afterExec.firstWhere((m) => m.smsId == 5);

      expect(msg3.primaryCategory, 'bill');
      expect(msg4.primaryCategory, 'travel');
      expect(msg5.primaryCategory, 'promo');
      expect(msg5.amountRial, isNull);
      expect(msg5.bankName, isNull);

      // Pin limit invariant (max 2 pinned in 'bill') was preserved.
      final billMessages = afterExec.where((m) => m.primaryCategory == 'bill');
      expect(billMessages.where((m) => m.isPinned).length, 2);
    });
  });

  group('Custom Rules & Detail Sheet Widget Flows', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('CustomRulesPage lets user add rule and run reclassification preview/execute', (tester) async {
      final rulesController = CustomRulesController(
        channel: const MethodChannel('com.example.sms_manager/sms_test_ui'),
      );
      final repo = _InMemoryRuleRepository([
        MessageEntity(
          smsId: 10,
          address: '300077',
          normalizedAddress: '300077',
          body: 'صورتحساب آب مصرفی',
          date: DateTime(2026, 12, 2),
          isRead: false,
          primaryCategory: 'unknown',
        ),
      ]);
      final useCase = ReclassifyMessagesUseCase(repository: repo);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: CustomRulesPage(
            rulesController: rulesController,
            reclassifyUseCase: useCase,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('هنوز قانونی تعریف نشده است'), findsOneWidget);

      await tester.tap(find.text('افزودن قانون').first);
      await tester.pumpAndSettle();

      // Validation if sender empty
      await tester.tap(find.text('ذخیره قانون'));
      await tester.pumpAndSettle();
      expect(find.text('لطفاً سرشماره یا فرستنده را وارد کنید.'), findsOneWidget);

      // Select 'قبوض' folder and enter sender '300077'
      await tester.ensureVisible(find.text('قبوض'));
      await tester.tap(find.text('قبوض'));
      await tester.pump();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '300077');
      await tester.tap(find.text('ذخیره قانون'));
      await tester.pumpAndSettle();

      expect(rulesController.rules.length, 1);
      expect(find.text('فرستنده: 300077'), findsOneWidget);

      // Trigger re-classify dialog via AppBar icon or SnackBar action
      await tester.tap(find.byTooltip('دسته‌بندی مجدد همه پیام‌ها'));
      await tester.pumpAndSettle();

      expect(find.text('تعداد پیام‌های تغییر پوشه: ۱'), findsOneWidget);
      await tester.tap(find.text('اجرای دسته‌بندی مجدد'));
      await tester.pumpAndSettle();

      expect(repo.currentMessages.first.primaryCategory, 'bill');
    });

    testWidgets('MessageDetailSheet allows moving folder and creating quick sender rule', (tester) async {
      final rulesController = CustomRulesController(
        channel: const MethodChannel('com.example.sms_manager/sms_test_sheet'),
      );
      final msg = MessageEntity(
        smsId: 77,
        address: '98300099',
        normalizedAddress: '98300099',
        body: 'سفارش شما ثبت شد',
        date: DateTime(2026, 12, 2, 14, 30),
        isRead: true,
        primaryCategory: 'unknown',
      );
      final repo = _InMemoryRuleRepository([msg]);
      final useCase = ReclassifyMessagesUseCase(repository: repo);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showMessageDetailSheet(
                  context: context,
                  message: msg,
                  repository: repo,
                  customRulesController: rulesController,
                  reclassifyUseCase: useCase,
                ),
                child: const Text('OPEN_SHEET'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_SHEET'));
      await tester.pumpAndSettle();

      // Move single message to 'سفارش و مرسوله'
      await tester.tap(find.text('تغییر پوشه'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سفارش و مرسوله'));
      await tester.pumpAndSettle();

      expect(repo.categoryUpdates.last.category, 'order');
      expect(repo.categoryUpdates.last.userOverride, isTrue);

      // Create quick rule pre-filled from sender
      await tester.tap(find.text('ساخت قانون از فرستنده'));
      await tester.pumpAndSettle();
      expect(find.text('98300099'), findsWidgets);

      await tester.tap(find.text('ذخیره قانون'));
      await tester.pumpAndSettle();

      expect(rulesController.rules.length, 1);
      expect(rulesController.rules.first.senderPattern, '98300099');
      expect(rulesController.rules.first.targetCategoryId, 'order');
    });
  });
}
