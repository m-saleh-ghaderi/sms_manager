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

      // Bare retail "خرید + مبلغ" from an unknown short code without card/balance/bank
      // must NOT pollute the bank folder.
      final barePurchase = classifier.classify(
        body: 'خرید 350,000 ریال',
        senderAddress: '50001234',
      );
      expect(barePurchase.categoryId, isNot('bank'));

      final purchaseWithCard = classifier.classify(
        body: 'خرید 350,000 ریال کارت *4532',
        senderAddress: '50001234',
      );
      expect(purchaseWithCard.categoryId, 'bank');
      expect(purchaseWithCard.txType, TransactionType.debit);
      expect(purchaseWithCard.amountRial, 350000);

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

    test(
        'watchDistinctBanks(onlyWithFinancialData: true) excludes info-only rows and sorts سایر بانک‌ها last',
        () async {
      final now = DateTime(2026, 12, 21, 12);
      await repo.upsertMessages([
        MessageEntity(
          smsId: 20,
          address: '+9830001111',
          normalizedAddress: '30001111',
          body: 'واریز 500,000 ریال *4532',
          date: now,
          isRead: true,
          primaryCategory: 'bank',
          amountRial: 500000,
          txType: TransactionType.credit,
          bankName: 'سایر بانک‌ها',
        ),
        MessageEntity(
          smsId: 21,
          address: '+9830001112',
          normalizedAddress: '30001112',
          body: 'برداشت 100,000 ریال *4532',
          date: now.subtract(const Duration(minutes: 1)),
          isRead: true,
          primaryCategory: 'bank',
          amountRial: 100000,
          txType: TransactionType.debit,
          bankName: 'سایر بانک‌ها',
        ),
        MessageEntity(
          smsId: 22,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'مانده حساب *9911: 9,000,000 ریال',
          date: now.subtract(const Duration(minutes: 2)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          balanceRial: 9000000,
        ),
        MessageEntity(
          smsId: 23,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'بانک ملی: اطلاعیه سرویس شبا',
          date: now.subtract(const Duration(minutes: 3)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملی',
        ),
      ]);

      final allBanks = await repo.watchDistinctBanks().first;
      expect(allBanks, ['بانک ملت', 'بانک ملی', 'سایر بانک‌ها']);

      final financialBanks =
          await repo.watchDistinctBanks(onlyWithFinancialData: true).first;
      expect(financialBanks, ['بانک ملت', 'سایر بانک‌ها']);
      expect(MessageSyncService.currentClassifierVersion, greaterThanOrEqualTo(5));
    });
  });

  group('Real-world non-bank leak fixes & Shetab BIN recognition', () {
    const classifier = MessageClassifier();

    test('blocks all 7 reported non-bank samples from bank category', () {
      const missedCall =
          'شما در تاريخ 30/09/1405 12:09 تعداد 1 تماس از 0913 داشته ايد.';
      expect(
        classifier.classify(body: missedCall, senderAddress: '989981600722').categoryId,
        'operator',
      );

      const chargeLottery =
          'با خريد هر شارژ 100,000 توماني يا افزايش اعتبار به همين ميزان، يک امتياز در قرعه کشي 10 جايزه 400 ميليوني دريافت کنيد.';
      expect(
        classifier.classify(body: chargeLottery, senderAddress: '985000310403').categoryId,
        isNot('bank'),
      );

      const jibJetNoPersianBrand = '''
الآن بسته اینترنتی بخر، آخر ماه پرداخت کن.
مشترک
شما 1500000 ریال اعتبار در حساب جیب جت خود دارید.
برای استفاده از این اعتبار،هنگام خرید بسته، گزینه "پرداخت اعتباری جیب جت" رو انتخاب کنید.
https://my.irancell.ir/dlp?id=bnpl&ph=989330720844''';
      expect(
        classifier.classify(body: jibJetNoPersianBrand, senderAddress: '9890001638').categoryId,
        'operator',
      );

      const topickBalance = '''
موجودی 170 تومن
پرداخت کمتر=استفاده از امتیاز
topickshop.com/vip
لغو11''';
      expect(
        classifier.classify(body: topickBalance, senderAddress: '9850002724').categoryId,
        isNot('bank'),
      );

      const irancellReceiptWithMellat = '''
مشترک گرامی 9366955422,
با تشکر از پرداخت شما.
هزینه تراکنش با احتساب مالیات بر ارزش افزوده: 2,200,000 ریال، ازطریق بانک Mellat Bank، شماره پیگیری بانکی: 354335245615 و شماره پرداخت: 888900497113300465.
بررسی جزئیات :
*555*1*2#
https://my.irancell.ir
در صورت خرید شارژ از طریق سرویس اعتباری، شما می توانید بدهی خود را از طریق کارت های عضو شتاب تا پایان ماه تسویه کنید.
https://my.irancell.ir/dlp?id=bnpl''';
      expect(
        classifier.classify(body: irancellReceiptWithMellat, senderAddress: 'Irancell').categoryId,
        'operator',
      );

      const digikalaWallet = '''
تبریک! کیف پول شما 200 تومان، برای خرید از سوپرمارکت فوری دیجی‌کالا شارژ شد 🎁
مهلت استفاده: یک هفته⏰
https://dgka.me/gtsd''';
      expect(
        classifier.classify(body: digikalaWallet, senderAddress: '98500030656').categoryId,
        isNot('bank'),
      );

      const snappPayCashback = '''
پرداخت موفق با اسنپ‌پی!
تبریک! مبلغ ۱۸۸,۸۸۰ تومان بازگشت وجه، به کیف پول‌تان واریز شد.
جزئیات بازگشت وجه: https://l.snpy.ir/wqbxd''';
      expect(
        classifier.classify(body: snappPayCashback, senderAddress: 'SnappPay').categoryId,
        isNot('bank'),
      );

      const bareRetailPurchase = 'خرید 250,000 تومان انجام شد';
      expect(
        classifier.classify(body: bareRetailPurchase, senderAddress: '50001234').categoryId,
        isNot('bank'),
      );
    });

    test('identifies Iranian banks from Shetab 6/8-digit BINs and hides raw numeric prefixes', () {
      final blu = classifier.classify(
        body: 'برداشت 500,000 ریال از کارت 6219-8619-****-1234',
        senderAddress: '+9830009911',
      );
      expect(blu.categoryId, 'bank');
      expect(blu.bankName, 'بلوبانک');
      expect(blu.cardTail, '1234');

      final saman = classifier.classify(
        body: 'برداشت 500,000 ریال از کارت 6219-86**-****-1234',
        senderAddress: '+9830009911',
      );
      expect(saman.categoryId, 'bank');
      expect(saman.bankName, 'بانک سامان');

      final melli = classifier.classify(
        body: 'خرید 300,000 ریال کارت 6037-99**-****-4532 مانده 8,000,000 ریال',
        senderAddress: '9820001234',
      );
      expect(melli.categoryId, 'bank');
      expect(melli.bankName, 'بانک ملی');
      expect(melli.amountRial, 300000);
      expect(melli.txType, TransactionType.debit);

      final mellat = classifier.classify(
        body: 'واریز 900,000 ریال کارت 610433******9911',
        senderAddress: '50001234',
      );
      expect(mellat.categoryId, 'bank');
      expect(mellat.bankName, 'بانک ملت');

      final pasargad = classifier.classify(
        body: 'برداشت 100,000 ریال کارت 5022-29**-****-7788',
        senderAddress: '+9830001234',
      );
      expect(pasargad.categoryId, 'bank');
      expect(pasargad.bankName, 'بانک پاسارگاد');

      final unknown = classifier.classify(
        body: 'واریز 500,000 ریال به حساب *4532',
        senderAddress: '+9830009999',
      );
      expect(unknown.categoryId, 'bank');
      expect(unknown.bankName, 'سایر بانک‌ها');
    });

    test('extracts tx amount when preceded by unitless balance line', () {
      final result = classifier.classify(
        body: 'بانک ملت\nمانده قبلی: 10,000,000\nواریز: 500,000 ریال',
        senderAddress: 'BankMellat',
      );
      expect(result.categoryId, 'bank');
      expect(result.balanceRial, 10000000);
      expect(result.amountRial, 500000);
      expect(result.txType, TransactionType.credit);
    });

    test('preserves genuine bank debit mentioning a store when card and balance are present', () {
      final realDebit = classifier.classify(
        body: 'بانک ملت\nبرداشت 500,000 ریال\nکارت *4532\nخرید از دیجی کالا\nمانده 10,000,000 ریال',
        senderAddress: 'BankMellat',
      );
      expect(realDebit.categoryId, 'bank');
      expect(realDebit.bankName, 'بانک ملت');
      expect(realDebit.amountRial, 500000);
      expect(realDebit.txType, TransactionType.debit);
      expect(realDebit.balanceRial, 10000000);
      expect(realDebit.cardTail, '4532');
    });

    test('parses all real unitless and signed Iranian bank SMS samples accurately', () {
      // 1. Bank Keshavarzi (no space, no currency unit, trailing star, bki. ir)
      const keshavarzi = '''
برداشت2,200,000
مانده183,862,174
051001-12:13
کارت1882*
bki. ir''';
      final r1 = classifier.classify(body: keshavarzi, senderAddress: '30001234');
      expect(r1.categoryId, 'bank');
      expect(r1.bankName, 'بانک کشاورزی');
      expect(r1.txType, TransactionType.debit);
      expect(r1.amountRial, 2200000);
      expect(r1.balanceRial, 183862174);
      expect(r1.cardTail, '1882');

      // 2. Bank Melli transfer with trailing minus and no currency unit
      const melliTransfer = '''
بانك ملي ايران
انتقال:27,018,000-
حساب:94008
مانده:70,119
0930-16:51''';
      final r2 = classifier.classify(body: melliTransfer, senderAddress: '983000999');
      expect(r2.categoryId, 'bank');
      expect(r2.bankName, 'بانک ملی');
      expect(r2.txType, TransactionType.debit);
      expect(r2.amountRial, 27018000);
      expect(r2.balanceRial, 70119);

      // 3. Leading + signed deposit without verb or currency unit
      const signedCredit = '''
10.5447112.9
+250,000 
09/30_08:24
مانده: 77,812,069''';
      final r3 = classifier.classify(body: signedCredit, senderAddress: '30009999');
      expect(r3.categoryId, 'bank');
      expect(r3.txType, TransactionType.credit);
      expect(r3.amountRial, 250000);
      expect(r3.balanceRial, 77812069);

      // 4. Trailing - signed debit without verb or currency unit
      const trailingDebit = '''
561079017913384221
435,000-
1405/9/25-8:36
مانده:16,498,084''';
      final r4 = classifier.classify(body: trailingDebit, senderAddress: '30009999');
      expect(r4.categoryId, 'bank');
      expect(r4.txType, TransactionType.debit);
      expect(r4.amountRial, 435000);
      expect(r4.balanceRial, 16498084);

      // 5 & 6. Bank Melli dynamic password (OTP) messages must stay in otp
      const melliOtp1 = '''
بانك ملي
603770*1882
 انتقال به
مبلغ 27,000,000
رمز 2280338''';
      expect(
        classifier.classify(body: melliOtp1, senderAddress: 'BankMelli').categoryId,
        'otp',
      );

      const melliOtp2 = '''
بانك ملي
خريد
قبضينو 
مبلغ 319,680
رمز 3062615''';
      expect(
        classifier.classify(body: melliOtp2, senderAddress: 'BankMelli').categoryId,
        'otp',
      );

      // 7 & 8. Masked account leading - debits
      const maskedDebit1 = '''
10.5447***.1
-250,000 
09/29_10:11
مانده: 77,562,069''';
      final r7 = classifier.classify(body: maskedDebit1, senderAddress: '30009999');
      expect(r7.categoryId, 'bank');
      expect(r7.txType, TransactionType.debit);
      expect(r7.amountRial, 250000);
      expect(r7.balanceRial, 77562069);

      const maskedDebit2 = '''
10.5**7179.1
-39,913,104 
09/21_13:00
مانده: 91,700,069''';
      final r8 = classifier.classify(body: maskedDebit2, senderAddress: '30009999');
      expect(r8.categoryId, 'bank');
      expect(r8.txType, TransactionType.debit);
      expect(r8.amountRial, 39913104);
      expect(r8.balanceRial, 91700069);

      // 9. Bank Melli Justice Shares dividend with trailing +
      const dividend = '''
بانك ملي ايران
سود سهام عدالت:10,599,733+
حساب:94008
مانده:27,088,119
0927-01:43''';
      final r9 = classifier.classify(body: dividend, senderAddress: '983000999');
      expect(r9.categoryId, 'bank');
      expect(r9.bankName, 'بانک ملی');
      expect(r9.txType, TransactionType.credit);
      expect(r9.amountRial, 10599733);
      expect(r9.balanceRial, 27088119);

      // 10. Bank Melli online purchase with joined spelling and trailing -
      const onlinePurchase = '''
بانك ملي ايران
خريداينترنتي:409,200-
حساب:94008
مانده:16,808,066
0925-14:32''';
      final r10 = classifier.classify(body: onlinePurchase, senderAddress: '983000999');
      expect(r10.categoryId, 'bank');
      expect(r10.bankName, 'بانک ملی');
      expect(r10.txType, TransactionType.debit);
      expect(r10.amountRial, 409200);
      expect(r10.balanceRial, 16808066);

      expect(MessageSyncService.currentClassifierVersion, greaterThanOrEqualTo(6));
    });
  });
}
