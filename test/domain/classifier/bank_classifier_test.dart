import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/classifier/bank_identifier.dart';
import 'package:sms_manager/domain/classifier/message_classifier.dart';
import 'package:sms_manager/domain/entities/financial_insights.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/usecases/compute_bank_balances.dart';
import 'package:sms_manager/domain/usecases/compute_financial_insights.dart';
import 'package:sms_manager/domain/usecases/reclassify_messages_usecase.dart';

class _EmptySmsSource implements SmsSource {
  const _EmptySmsSource();

  @override
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      const [];

  @override
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      const [];

  @override
  Future<bool> dialNumber(String phoneNumber) async => true;

  @override
  Future<int> getInboxCount() async => 0;

  @override
  Future<int?> findRecentSmsId({
    required String address,
    required String body,
    DateTime? minDate,
  }) async =>
      null;
}

class _CountingContactsSource extends ContactsSource {
  _CountingContactsSource(this.numbers);

  final Set<String> numbers;
  int calls = 0;

  @override
  Future<Set<String>> getNormalizedNumbers() async {
    calls++;
    return numbers;
  }

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

void main() {
  const classifier = MessageClassifier();

  group('Real-world non-bank 9 sample SMS isolation & routing', () {
    final samples = <({
      String name,
      String sender,
      String body,
      String expectedCategory,
    })>[
      (
        name: '1. TOPICKSHOP wallet & 4-installment promo',
        sender: '985000310403',
        body: '''
میدونستی 626تومن تخفیف تو کیف پولته؟🧳
➕با کف خرید 3,1میلیون
✅از اعتبارت استفاده کن
🔥تخفیف بگیر
💰4قسطه بپرداز
TOPICKSHOP.COM
لغو11
''',
        expectedCategory: 'promo',
      ),
      (
        name: '2. CafeTadris installment + lottery ad',
        sender: '9850002724',
        body: '''
نارنجی بازار کافه‌تدریس شروع شده! 🔥
بیشترین تخفیف + ثبت‌نام قسطی + قرعه‌کشی بورسیه کامل
فقط تا ۱۹ آذر

https://ctdrs.ir/mbz1821
لغو11
''',
        expectedCategory: 'promo',
      ),
      (
        name: '3. Azki / SnappBimeh renewal with coupon code',
        sender: 'azki',
        body: '''
برای تمدید بیمه‌ات فقط ۵ روز فرصت داری🔔
اسنپ‌بیمه با تخفیف‌های میلیونی و پرداخت قسطی کنارته!
کد تخفیف: NT9K
بیمه کنید:
l.snpy.ir/5jcdi
''',
        expectedCategory: 'discount',
      ),
      (
        name: '4. SnappBimeh third-party insurance renewal with coupon',
        sender: '98500030656',
        body: '''
کاربر عزیز اسنپ‌بیمه،
بیمه شخص ثالث پراید شما تنها ۵ روز دیگه اعتبار داره!
با اسنپ‌بیمه می‌تونی قسطی و با تخفیف بیمه ماشینت رو تمدید کنی.
کد تخفیف: rmndr2r
لینک تمدید بیمه:
''',
        expectedCategory: 'discount',
      ),
      (
        name: '5. Maktabkhooneh reversed percent (تخفیف ۸۲%) + لغو۱۱',
        sender: '9890001638',
        body: '''
تخفیف ۸۲% خرید اشتراک یکساله مکتب‌خونه!
به مناسبت روز دانشجو🎉

دسترسی به ۶‌۰۰۰ دوره آموزشی
+گواهینامه اتمام هر دوره🎓

کد: ST-8E80H8TW
تا فردا
پرداخت قسطی👇
weurl.co/OpfzN2
لغو۱۱
''',
        expectedCategory: 'discount',
      ),
      (
        name: '6. TapsiDoctor / DigiPay 4-installment promo',
        sender: '985000304002',
        body: '''
انواع دارو و مکمل رو از تپسی‌دکتر بخر🧡
۴ قسطه با دیجی‌پی پرداخت کن
زیر ۱ ساعت از داروخانه میرسه دستت👇
dgpay.ir/gRMxzS
لغو11
''',
        expectedCategory: 'promo',
      ),
      (
        name: '7. DigiPay third-party insurance discount + لغو11',
        sender: '989981600722',
        body: '''
بخشودگی جرائم بیمه شخص ثالث
+ ۱۵٪ تخفیف دیجی‌پی🎁
با پرداخت ۶ قسطه
📌 کد تخفیف: MDP9
⏰ فرصت محدود👇
dgpay.ir/BzMnSh
لغو11
''',
        expectedCategory: 'discount',
      ),
      (
        name: '8. Irancell JibJet credit deposit SMS',
        sender: '9444073549',
        body: '''
واریز  2000000 ریال
مشترک
حساب اعتباری جیب جت شما شارژ شد!
فعال‌سازی از ایرانسل من  > جیب‌جت > درخواست اعتبار
بازپرداخت در آخر ماه
قابل استفاده برای بسته اینترنت و شارژ
''',
        expectedCategory: 'operator',
      ),
      (
        name: '9. Cosmetics prefix percent (%40تخفیف) + 4-installment',
        sender: '985000310403',
        body: '''
فقط 24 ساعت مونده⏳
%40تخفیف آرایشی بهداشتی❗
4 قسطه💰
urls.st/csm
لغو11
''',
        expectedCategory: 'discount',
      ),
    ];

    for (final sample in samples) {
      test(sample.name, () {
        final result = classifier.classify(
          body: sample.body,
          senderAddress: sample.sender,
        );
        expect(result.categoryId, sample.expectedCategory);
        expect(result.bankName, isNull);
        expect(result.amountRial, isNull);
        expect(result.balanceRial, isNull);
        expect(result.cardTail, isNull);
      });
    }
  });

  group('Anti-false-positive guards & edge cases', () {
    test('pec token does not collide with ordinary words like special', () {
      expect(
        BankIdentifier.matchKnownBank(
          normalizedText: 'فروش ویژه محصولات',
          normalizedAddress: 'specialshop',
        ),
        isNull,
      );
      expect(
        BankIdentifier.matchKnownBank(
          normalizedText: 'تراکنش موفق',
          normalizedAddress: 'pec',
        ),
        'بانک پارسیان',
      );
    });

    test('لغو11 marketing SMS mentioning a bank without real tx goes to promo',
        () {
      final appPromo = classifier.classify(
        body: 'بانک ملت: همراه‌بانک جدید را نصب کنید و امکانات ویژه بگیرید. لغو ۱۱',
        senderAddress: 'BankMellat',
      );
      expect(appPromo.categoryId, 'promo');

      final loanPromo = classifier.classify(
        body: 'بانک مهر ایران: وام ۵۰ میلیون تومان بدون ضامن در جشنواره پاییزه! لغو11',
        senderAddress: '30001234',
      );
      expect(loanPromo.categoryId, 'promo');
    });

    test('real insurance payment bill with bill/payment IDs stays in bill', () {
      final res = classifier.classify(
        body: 'قبض بیمه شخص ثالث صادر شد. مبلغ قبض: 25,000,000 ریال شناسه قبض: 123456789 شناسه پرداخت: 987654321',
        senderAddress: '9850004444',
      );
      expect(res.categoryId, 'bill');
    });

    test('USSD *1234 and non-financial inventory counts stay out of bank', () {
      final ussd = classifier.classify(
        body: 'برای فعالسازی کد *100*1234# را شماره‌گیری کنید',
        senderAddress: '9850007777',
      );
      expect(ussd.categoryId, isNot('bank'));

      final irancellFree0RialWithUssd = classifier.classify(
        body: '''
مشترک گرامي  ، 
بسته 3 گيگ اينترنت رايگان همان روز با هزينه 0 ريال تا تاريخ 1405/09/18 فعال شد، براي استفاده ازاين بسته،  دستگاه را يک بار خاموش و مجددا روشن کنيد.
بررسي جزئيات در
*555*1*4#
*141*4444#
يا با مراجعه به اپليکيشن ايرانسل من
https://my.irancell.ir
توجه: شامل تعرفه مصرف داخلي نميباشد
''',
        senderAddress: 'Irancell',
      );
      expect(irancellFree0RialWithUssd.categoryId, 'operator');
      expect(irancellFree0RialWithUssd.cardTail, isNull);
      expect(irancellFree0RialWithUssd.amountRial, isNull);

      final generic0RialWithUssd = classifier.classify(
        body: 'فعال شد با هزینه 0 ریال کد *141*4444# خرید',
        senderAddress: '9850007777',
      );
      expect(generic0RialWithUssd.categoryId, isNot('bank'));
      expect(generic0RialWithUssd.cardTail, isNull);

      final snappBimehHehAbove = classifier.classify(
        body: '''
دیگه وقتی نمونده⏰
تا بیمۀ ثالثت منقضی نشده، با اسنپ‌بیمه قسطی و با تخفیف تمدیدش کن!
کد تخفیف: NT9K
لینک خرید👇
l.snpy.ir/5jcdi
''',
        senderAddress: '98500030656',
      );
      expect(snappBimehHehAbove.categoryId, 'discount');
      expect(snappBimehHehAbove.bankName, isNull);

      final azkiCancel11InlineUrl = classifier.classify(
        body: '''
صالح عزیز
از اعتبار بیمه شخص ثالث شما ۵ روز باقی مونده
با ازکی می‌تونید بیمه‌ ثالث ماشین‌تون رو فقط در چند دقیقه، راحت و بدون دردسر تمدید کنید!
✅قسطی و بدون سود
🔗 https://w.azki.com/UpmJOG

لغو 11l.eu/1
''',
        senderAddress: 'azki',
      );
      expect(azkiCancel11InlineUrl.categoryId, 'promo');
      expect(azkiCancel11InlineUrl.bankName, isNull);

      final stock = classifier.classify(
        body: 'هشدار سیستم: موجودی کالا: 5 عدد باقی مانده است',
        senderAddress: '9850008888',
      );
      expect(stock.categoryId, isNot('bank'));
    });

    test('OTP SMS mentioning bank name and amount stays otp', () {
      final otp = classifier.classify(
        body: 'بانک ملت\nرمز پویا: 482910\nمبلغ: 500,000 ریال\nپذیرنده: دیجی‌کالا',
        senderAddress: 'BankMellat',
      );
      expect(otp.categoryId, 'otp');
    });

    test('genuine bank purchase of Irancell recharge with card stays bank', () {
      final tx = classifier.classify(
        body: 'بانک ملت: خرید شارژ ایرانسل مبلغ 50,000 ریال کارت *4532 مانده 1,200,000 ریال',
        senderAddress: 'BankMellat',
      );
      expect(tx.categoryId, 'bank');
      expect(tx.bankName, 'بانک ملت');
      expect(tx.amountRial, 50000);
      expect(tx.cardTail, '4532');
    });
  });

  group('Genuine short & numeric-sender bank SMS (positive tests)', () {
    test('numeric short codes with action + currency amount classify as bank', () {
      final deposit = classifier.classify(
        body: 'واریز 5,000,000 ریال',
        senderAddress: '30001234',
      );
      expect(deposit.categoryId, 'bank');
      expect(deposit.txType, TransactionType.credit);
      expect(deposit.amountRial, 5000000);

      final withdraw = classifier.classify(
        body: 'برداشت 250,000 تومان',
        senderAddress: '20001234',
      );
      expect(withdraw.categoryId, 'bank');
      expect(withdraw.txType, TransactionType.debit);
      expect(withdraw.amountRial, 2500000);

      final purchase = classifier.classify(
        body: 'خرید 350,000 ریال',
        senderAddress: '50001234',
      );
      expect(purchase.categoryId, 'bank');
      expect(purchase.txType, TransactionType.debit);
      expect(purchase.amountRial, 350000);

      final transfer = classifier.classify(
        body: 'انتقال 1,200,000 ریال',
        senderAddress: '9830009111',
      );
      expect(transfer.categoryId, 'bank');
      expect(transfer.txType, TransactionType.debit);
      expect(transfer.amountRial, 1200000);
    });

    test('numeric short codes with numeric balance without unit classify as bank',
        () {
      final shortBalance = classifier.classify(
        body: 'مانده 14,500,000',
        senderAddress: '30001414',
      );
      expect(shortBalance.categoryId, 'bank');
      expect(shortBalance.balanceRial, 14500000);

      final accountBalance = classifier.classify(
        body: 'موجودی حساب: 28,000,000',
        senderAddress: '30001414',
      );
      expect(accountBalance.categoryId, 'bank');
      expect(accountBalance.balanceRial, 28000000);
    });

    test('numeric short code with masked card + bank verb classifies as bank',
        () {
      final res = classifier.classify(
        body: '*4532\nبرداشت 200,000 ریال',
        senderAddress: '30001414',
      );
      expect(res.categoryId, 'bank');
      expect(res.cardTail, '4532');
      expect(res.amountRial, 200000);
    });

    test('exact bank loan installment phrases classify as bank', () {
      final loanInstallment = classifier.classify(
        body: 'سررسید قسط وام مبلغ 15,000,000 ریال',
        senderAddress: '30009999',
      );
      expect(loanInstallment.categoryId, 'bank');
      expect(loanInstallment.amountRial, 15000000);
    });

    test('handles ZWNJ phrases (کارت‌به‌کارت / بانک‌پاسارگاد) & slash amounts',
        () {
      final zwnjBank = classifier.classify(
        body: 'بانک‌پاسارگاد\nکارت‌به‌کارت 1/500/000 ریال از *4532\nمانده: 12/000/000 ریال',
        senderAddress: '30005555',
      );
      expect(zwnjBank.categoryId, 'bank');
      expect(zwnjBank.bankName, 'بانک پاسارگاد');
      expect(zwnjBank.amountRial, 1500000);
      expect(zwnjBank.balanceRial, 12000000);
      expect(zwnjBank.cardTail, '4532');
    });

    test('recognizes neobanks (BluBank, Wepod, Bankino)', () {
      expect(
        classifier
            .classify(
              body: 'بلوبانک: واریز ۶۰۰٬۰۰۰ تومان مانده ۵٬۰۰۰٬۰۰۰ تومان',
              senderAddress: 'BluBank',
            )
            .bankName,
        'بلوبانک',
      );
      expect(
        classifier
            .classify(
              body: 'ویپاد: برداشت ۲۰۰٬۰۰۰ تومان مانده ۱٬۲۰۰٬۰۰۰ تومان',
              senderAddress: 'Wepod',
            )
            .bankName,
        'ویپاد',
      );
      expect(
        classifier
            .classify(
              body: 'بانکینو: واریز ۱۰۰٬۰۰۰ تومان مانده ۸۰۰٬۰۰۰ تومان',
              senderAddress: 'Bankino',
            )
            .bankName,
        'بانکینو',
      );
    });
  });

  group('One-time classifier v2 migration on existing SQLite DB', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() async {
      await db.close();
    });

    test(
        'syncInbox reclassifies previously misclassified bank rows once while preserving manual overrides',
        () async {
      final now = DateTime(2026, 12, 8, 12);
      await repo.upsertMessages([
        // Previously misclassified Azki renewal
        MessageEntity(
          smsId: 1,
          address: 'azki',
          normalizedAddress: 'azki',
          body: 'بیمه شخص ثالث پراید! با اسنپ‌بیمه قسطی تمدید کن کد تخفیف: rmndr2r',
          date: now,
          isRead: false,
          primaryCategory: 'bank',
          bankName: 'azki',
        ),
        // Previously misclassified JibJet deposit
        MessageEntity(
          smsId: 2,
          address: '9444073549',
          normalizedAddress: '9444073549',
          body: 'واریز 2000000 ریال حساب اعتباری جیب جت از ایرانسل من برای بسته اینترنت و شارژ',
          date: now.add(const Duration(minutes: 1)),
          isRead: false,
          primaryCategory: 'bank',
          amountRial: 2000000,
          txType: TransactionType.credit,
          bankName: '9444073549',
        ),
        // User manual override must stay untouched
        MessageEntity(
          smsId: 3,
          address: '9850002724',
          normalizedAddress: '9850002724',
          body: 'ثبت‌نام قسطی کافه‌تدریس لغو11',
          date: now.add(const Duration(minutes: 2)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: '9850002724',
          userOverride: true,
        ),
        // Genuine bank SMS stays in bank
        MessageEntity(
          smsId: 4,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت واریز 5,000,000 ریال *4532 مانده 30,300,000 ریال',
          date: now.add(const Duration(minutes: 3)),
          isRead: true,
          primaryCategory: 'bank',
          amountRial: 5000000,
          txType: TransactionType.credit,
          bankName: 'بانک ملت',
          balanceRial: 30300000,
          cardTail: '4532',
        ),
      ]);

      final contacts = _CountingContactsSource(const {});
      final useCase = ReclassifyMessagesUseCase(
        repository: repo,
        contactNumbersLoader: contacts.getNormalizedNumbers,
      );
      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: contacts,
        messageRepository: repo,
        reclassifyUseCase: useCase,
        preferencesProvider: SharedPreferences.getInstance,
      );

      await sync.syncInbox();

      final rows = await repo.getAllMessagesForReclassification();
      final msg1 = rows.firstWhere((m) => m.smsId == 1);
      final msg2 = rows.firstWhere((m) => m.smsId == 2);
      final msg3 = rows.firstWhere((m) => m.smsId == 3);
      final msg4 = rows.firstWhere((m) => m.smsId == 4);

      expect(msg1.primaryCategory, 'discount');
      expect(msg1.bankName, isNull);
      expect(msg2.primaryCategory, 'operator');
      expect(msg2.bankName, isNull);
      expect(msg2.amountRial, isNull);
      expect(msg3.primaryCategory, 'bank');
      expect(msg3.userOverride, isTrue);
      expect(msg4.primaryCategory, 'bank');
      expect(msg4.bankName, 'بانک ملت');

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt(MessageSyncService.classifierVersionPrefsKey),
        MessageSyncService.currentClassifierVersion,
      );

      // Second sync must NOT re-trigger contacts loader for reclassification.
      expect(contacts.calls, 1);
      await sync.syncInbox();
      expect(contacts.calls, 1);
    });

    test(
        'watchBankTransactions and ComputeFinancialInsights exclude non-tx bank rows while preserving balance-only portfolio',
        () async {
      final now = DateTime.now();
      await repo.upsertMessages([
        MessageEntity(
          smsId: 10,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت واریز 2,000,000 ریال *4532 مانده 10,000,000 ریال',
          date: now.subtract(const Duration(hours: 3)),
          isRead: true,
          primaryCategory: 'bank',
          amountRial: 2000000,
          txType: TransactionType.credit,
          bankName: 'بانک ملت',
          balanceRial: 10000000,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 11,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت مانده حساب *4532: 12,000,000 ریال',
          date: now.subtract(const Duration(hours: 2)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          balanceRial: 12000000,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 12,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'بانک ملی: اطلاعیه شبا و سرویس حساب',
          date: now.subtract(const Duration(hours: 1)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملی',
        ),
      ]);

      final range = InsightsDateRange.fromFilter(
        InsightsTimeFilter.currentMonth,
        now: now,
      );

      final dbTxs = await repo
          .watchBankTransactions(startDate: range.start, endDate: range.end)
          .first;
      expect(dbTxs.map((m) => m.smsId).toList(), [10]);

      final balanceRows = await repo.watchBankBalanceMessages().first;
      final portfolio = const ComputeBankBalances().compute(balanceRows);
      expect(portfolio.totalBalanceRial, 12000000);

      // Even if non-tx bank rows are supplied directly to ComputeFinancialInsights,
      // only credit/debit rows with amountRial > 0 remain in summary.transactions.
      final allBankRows = await repo.watchByCategory('bank').first;
      expect(allBankRows.length, 3);
      final summary = const ComputeFinancialInsights().compute(
        allBankRows,
        range: range,
      );
      expect(summary.transactionCount, 1);
      expect(summary.transactions.map((m) => m.smsId).toList(), [10]);
      expect(summary.totalCreditRial, 2000000);
      expect(summary.totalDebitRial, 0);
    });
  });
}
