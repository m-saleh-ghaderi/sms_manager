import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/services/external_link_launcher.dart';
import 'package:sms_manager/core/utils/currency_formatter.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/core/utils/otp_extractor.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';
import 'package:sms_manager/core/utils/text_normalizer.dart';
import 'package:sms_manager/domain/classifier/discount_expiry_parser.dart';
import 'package:sms_manager/domain/classifier/discount_offer_extractor.dart';
import 'package:sms_manager/domain/classifier/message_classifier.dart';
import 'package:sms_manager/domain/entities/custom_rule.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 3 text normalization', () {
    test('strips bidi marks without breaking numbers and unifies Arabic letters', () {
      expect(normalizeText('500\u200E,000\u200F ریال'), '500,000 ریال');
      expect(
        normalizeText('500\u200E,000\u200F ریال', zwnjAsSpace: true),
        '500,000 ریال',
      );
      expect(normalizeText('مسئول على مَـدرسه مؤمن'), 'مسیول علی مدرسه مومن');
      expect(normalizeDigits('۱۲٫۵٪ و ٩٬٠٠٠'), '12.5٪ و 9,000');
      expect(normalizeText('کد\u200Cورود', zwnjAsSpace: true), 'کد ورود');
    });
  });

  group('Phase 3 phone normalization & sender type', () {
    test('normalizes Iranian mobile, Persian digits, and service numbers safely', () {
      expect(normalizePhone('+98'), '');
      expect(normalizePhone('0098'), '');
      expect(normalizePhone('+9809123456789'), '09123456789');
      expect(normalizePhone('009809123456789'), '09123456789');
      expect(normalizePhone('9123456789'), '09123456789');
      expect(normalizePhone('۰۹۱۲-۳۴۵-۶۷۸۹'), '09123456789');
      expect(normalizePhone('+9830001414'), '30001414');
      expect(normalizePhone('009830001414'), '30001414');

      expect(detectSenderType('+98', {'0', ''}), SenderType.service);
      expect(detectSenderType('0098', {'0', ''}), SenderType.service);
      expect(
        detectSenderType('۰۹۱۲-۳۴۵-۶۷۸۹', {'09123456789'}),
        SenderType.contact,
      );
      expect(
        detectSenderType('+9830001414', {'09123456789'}),
        SenderType.service,
      );
    });
  });

  group('Phase 3 CustomRule hardening', () {
    test('rejects +98 / 0098 wildcard sender patterns and matches Persian-digit mobiles', () {
      final plus98Rule = CustomRule(
        id: 'wild',
        matchMode: CustomRuleMatchMode.senderOnly,
        senderPattern: '+98',
        targetCategoryId: 'promo',
        createdAt: DateTime(2026),
      );
      expect(
        plus98Rule.matches(
          address: '+9830001414',
          normalizedAddress: '30001414',
          body: 'test',
          isContact: false,
        ),
        isFalse,
      );
      expect(
        plus98Rule.matches(
          address: '3000',
          normalizedAddress: '3000',
          body: 'test',
          isContact: false,
        ),
        isFalse,
      );

      final mobileRule = CustomRule(
        id: 'mob',
        matchMode: CustomRuleMatchMode.senderOnly,
        senderPattern: '۰۹۱۲۳۴۵۶۷۸۹',
        targetCategoryId: 'order',
        createdAt: DateTime(2026),
      );
      expect(
        mobileRule.matches(
          address: '+98 912-345-6789',
          normalizedAddress: '',
          body: 'سفارش شما رسید',
          isContact: false,
        ),
        isTrue,
      );
      expect(
        mobileRule.matches(
          address: '09123456780',
          normalizedAddress: '09123456780',
          body: 'سفارش شما رسید',
          isContact: false,
        ),
        isFalse,
      );
    });

    test('fromJson returns null safely on malformed types instead of throwing', () {
      expect(
        CustomRule.fromJson({
          'id': 123,
          'targetCategoryId': 'bank',
        }),
        isNull,
      );
      expect(
        CustomRule.fromJson({
          'id': 'ok',
          'targetCategoryId': ['bank'],
        }),
        isNull,
      );

      final tolerant = CustomRule.fromJson({
        'id': 'r1',
        'name': 99,
        'matchMode': 42,
        'senderPattern': false,
        'keywords': 'not-a-list',
        'targetCategoryId': 'bank',
        'isEnabled': 'yes',
        'applyToContacts': 1,
        'createdAt': 'yesterday',
      });
      expect(tolerant, isNotNull);
      expect(tolerant!.name, isNull);
      expect(tolerant.senderPattern, isNull);
      expect(tolerant.keywords, isEmpty);
      expect(tolerant.isEnabled, isTrue);
      expect(tolerant.applyToContacts, isFalse);
      expect(tolerant.matchMode, CustomRuleMatchMode.senderOnly);
    });
  });

  group('Phase 3 OTP extractor', () {
    test('extracts Persian/Arabic/ZWNJ/LRM OTPs and rejects masked PANs and noise words', () {
      expect(extractOtpCode('کد تأیید: ۴۸۲۹۱'), '48291');
      expect(extractOtpCode('کد فعال‌سازی شما: ۶۵۴۳'), '6543');
      expect(extractOtpCode('رمز یک‌بار مصرف: \u200E908172'), '908172');
      expect(extractOtpCode('رمز دوم پویا: 123456'), '123456');
      expect(extractOtpCode('کد ورود شما: 12345678'), '12345678');

      expect(extractOtpCode('خرید از کارت 6037-****-****-4532 مبلغ 50000 ریال'), isNull);
      expect(extractOtpCode('shipping 1234'), isNull);
      expect(extractOtpCode('barcode 1234'), isNull);
    });
  });

  group('Phase 3 CurrencyFormatter', () {
    test('avoids -0 تومان and formats compact edge cases cleanly', () {
      expect(CurrencyFormatter.format(-5, CurrencyUnit.toman), '۰ تومان');
      expect(
        CurrencyFormatter.format(-5, CurrencyUnit.toman, isPersian: false),
        '0 Toman',
      );
      expect(
        CurrencyFormatter.formatCompact(-50000, CurrencyUnit.toman, isPersian: false),
        '-5K',
      );
      expect(
        CurrencyFormatter.formatCompact(9999990, CurrencyUnit.toman, isPersian: false),
        '1M',
      );
      expect(
        CurrencyFormatter.formatCompact(9999990, CurrencyUnit.toman, isPersian: true),
        '۱ م',
      );
      expect(
        CurrencyFormatter.formatCompact(20000000000, CurrencyUnit.toman, isPersian: false),
        '2B',
      );
    });
  });

  group('Phase 3 ExternalLinkLauncher', () {
    const channel = MethodChannel('com.example.sms_manager/sms');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('accepts case-insensitive HTTP/HTTPS and blocks unsafe or malformed URLs', () async {
      expect(await ExternalLinkLauncher.openUrl('HTTPS://Snapp.ir/deal'), isTrue);
      expect(calls.length, 1);
      expect((calls.single.arguments as Map)['url'], 'https://snapp.ir/deal');

      expect(await ExternalLinkLauncher.openUrl('javascript:alert(1)'), isFalse);
      expect(await ExternalLinkLauncher.openUrl('intent://foo'), isFalse);
      expect(await ExternalLinkLauncher.openUrl('https://'), isFalse);
      expect(
        await ExternalLinkLauncher.openUrl('https://bank.ir@evil.example/x'),
        isFalse,
      );
      expect(calls.length, 1);
    });
  });

  group('Phase 3 DiscountExpiryParser', () {
    const parser = DiscountExpiryParser();
    // 2026-12-01 corresponds to Jalali 1405/09/10.
    final azarDate = DateTime(2026, 12, 1, 12, 0);

    test('rejects false year percentages, partial words, working-day ranges, and stale year rollover', () {
      final percentAfterMonth = parser.parse(
        body: 'تا ۱۵ آذر ۳۰٪ تخفیف ویژه',
        receivedAt: azarDate,
      );
      expect(percentAfterMonth.jalaliExpiry, const JalaliDate(1405, 9, 15));

      final otherWord = parser.parse(
        body: 'تا ۱۰ دیگر منتظر بمانید',
        receivedAt: azarDate,
      );
      expect(otherWord.hasExpiry, isFalse);

      final digiWord = parser.parse(
        body: 'تا ۵ دیجی کالا تخفیف دارد',
        receivedAt: azarDate,
      );
      expect(digiWord.hasExpiry, isFalse);

      final workingDays = parser.parse(
        body: 'ارسال ظرف ۳ تا ۵ روز کاری انجام می‌شود',
        receivedAt: azarDate,
      );
      expect(workingDays.hasExpiry, isFalse);

      final pastOrdibehesht = parser.parse(
        body: 'جشنواره تا پایان اردیبهشت',
        receivedAt: azarDate,
      );
      expect(pastOrdibehesht.jalaliExpiry, const JalaliDate(1405, 2, 31));
    });
  });

  group('Phase 3 DiscountOfferExtractor', () {
    const extractor = DiscountOfferExtractor();
    final now = DateTime(2026, 12, 1, 12, 0);

    MessageEntity msg(String body, {String address = '30001234'}) =>
        MessageEntity(
          smsId: 1,
          address: address,
          normalizedAddress: address,
          body: body,
          date: now,
          isRead: false,
        );

    test('fixes brand greeting collisions, promo code false positives, and URL opt-out leakage', () {
      final greeting = extractor.extract(
        msg('با سلام، تخفیف ویژه محصولات آرایشی', address: '9850001234'),
        now: now,
      );
      expect(greeting.brandName, isNot('باسلام'));

      final bimeBazar = extractor.extract(
        msg('تخفیف تمدید بیمه ثالث در بیمه بازار', address: '9850001234'),
        now: now,
      );
      expect(bimeBazar.brandName, 'بیمه‌بازار');

      final voucher = extractor.extract(
        msg('Use voucher code: SAVE20 today'),
        now: now,
      );
      expect(voucher.promoCode, 'SAVE20');

      final domainCode = extractor.extract(
        msg('کد تخفیف: digikala.com'),
        now: now,
      );
      expect(domainCode.promoCode, isNull);

      final persianCode = extractor.extract(
        msg('کد تخفیف شما: NT9K'),
        now: now,
      );
      expect(persianCode.promoCode, 'NT9K');

      final optOutUrl = extractor.extract(
        msg('تخفیف بیمه\nلغو 11l.eu/1'),
        now: now,
      );
      expect(optOutUrl.actionUrl, isNull);

      final validHourUrl = extractor.extract(
        msg('تخفیف تا ساعت 11 برای سفارش شما https://snapp.ir/x'),
        now: now,
      );
      expect(validHourUrl.actionUrl, 'https://snapp.ir/x');

      final malformedUrl = extractor.extract(
        msg('پیشنهاد ویژه https://.'),
        now: now,
      );
      expect(malformedUrl.actionUrl, isNull);
    });
  });

  group('Phase 3 MessageClassifier', () {
    const classifier = MessageClassifier();

    test('detects tinyurl suspicious links, hyphen-masked PANs, and ZWNJ keywords', () {
      final suspicious = classifier.classify(
        body: 'برای دریافت جایزه روی tinyurl.com/abc123 بزنید',
        senderAddress: '50001234',
      );
      expect(suspicious.categoryId, 'suspicious');

      final bank = classifier.classify(
        body: 'خرید 500,000 ریال از کارت 6037-****-****-4532 مانده 12,000,000 ریال',
        senderAddress: '30001414',
      );
      expect(bank.categoryId, 'bank');
      expect(bank.cardTail, '4532');

      final otp = classifier.classify(
        body: 'کد\u200Cورود: 48291',
        senderAddress: '10002020',
      );
      expect(otp.categoryId, 'otp');

      final travel = classifier.classify(
        body: 'بلیط\u200Cهواپیما تهران مشهد صادر شد',
        senderAddress: 'ALIBABA',
      );
      expect(travel.categoryId, 'travel');

      final phishing = classifier.classify(
        body: 'حساب\u200Cمسدود شده است، سریع وارد شوید http://bit.ly/fake',
        senderAddress: '9850009999',
      );
      expect(phishing.categoryId, 'suspicious');
    });
  });
}
