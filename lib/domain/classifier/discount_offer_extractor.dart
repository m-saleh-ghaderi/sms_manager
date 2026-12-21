import 'package:flutter/foundation.dart';

import '../../core/utils/digit_formatter.dart';
import '../../core/utils/text_normalizer.dart';
import '../entities/message_entity.dart';
import 'bank_identifier.dart';
import 'discount_expiry_parser.dart';

/// Broad consumer category for organizing and filtering active discounts.
enum DiscountTopic {
  food,
  transport,
  insurance,
  shopping,
  digital,
  other,
}

/// Structured, UI-ready discount offer extracted from an SMS message.
@immutable
class DiscountOffer {
  const DiscountOffer({
    required this.message,
    required this.brandName,
    required this.topic,
    required this.expiry,
    required this.isActive,
    required this.isExpiringSoon,
    required this.summaryText,
    this.promoCode,
    this.discountValueLabel,
    this.actionUrl,
  });

  final MessageEntity message;
  final String brandName;
  final DiscountTopic topic;
  final DiscountExpiryInfo expiry;
  final bool isActive;
  final bool isExpiringSoon;
  final String summaryText;
  final String? promoCode;
  final String? discountValueLabel;
  final String? actionUrl;

  bool get hasPromoCode => promoCode != null && promoCode!.isNotEmpty;
  bool get hasActionUrl => actionUrl != null && actionUrl!.isNotEmpty;
}

class _BrandSpec {
  const _BrandSpec({
    required this.canonicalName,
    required this.topic,
    this.senderTokens = const [],
    this.bodyPhrases = const [],
    this.wordBoundOnly = false,
  });

  final String canonicalName;
  final DiscountTopic topic;
  final List<String> senderTokens;
  final List<String> bodyPhrases;
  final bool wordBoundOnly;
}

/// Extracts structured store/brand, topic, discount value, copyable promo code,
/// purchase URL, and active expiry status from discount SMS messages.
class DiscountOfferExtractor {
  const DiscountOfferExtractor({
    this.expiryParser = const DiscountExpiryParser(),
  });

  /// Undated discount SMS remain active on the active tab for 30 days so old
  /// unannotated offers do not clutter current discounts.
  static const Duration undatedActiveWindow = Duration(days: 30);

  /// Threshold highlighting offers expiring within 3 days.
  static const Duration expiringSoonThreshold = Duration(days: 3);

  final DiscountExpiryParser expiryParser;

  // Order matters: more specific sub-brands appear before parent brands.
  static const List<_BrandSpec> _brandSpecs = [
    _BrandSpec(
      canonicalName: 'اسنپ‌بیمه',
      topic: DiscountTopic.insurance,
      senderTokens: ['snappbimeh', 'snpy'],
      bodyPhrases: ['اسنپبیمه', 'اسنپ بیمه', 'l.snpy.ir'],
    ),
    _BrandSpec(
      canonicalName: 'اسنپ‌فود',
      topic: DiscountTopic.food,
      senderTokens: ['snappfood'],
      bodyPhrases: ['اسنپفود', 'اسنپ فود'],
    ),
    _BrandSpec(
      canonicalName: 'اسنپ‌مارکت',
      topic: DiscountTopic.food,
      senderTokens: ['snappmarket'],
      bodyPhrases: ['اسنپمارکت', 'اسنپ مارکت'],
    ),
    _BrandSpec(
      canonicalName: 'اسنپ‌تریپ',
      topic: DiscountTopic.transport,
      senderTokens: ['snapptrip'],
      bodyPhrases: ['اسنپتریپ', 'اسنپ تریپ'],
    ),
    _BrandSpec(
      canonicalName: 'اسنپ‌شاپ',
      topic: DiscountTopic.shopping,
      senderTokens: ['snappshop'],
      bodyPhrases: ['اسنپشاپ', 'اسنپ شاپ'],
    ),
    _BrandSpec(
      canonicalName: 'اسنپ',
      topic: DiscountTopic.transport,
      senderTokens: ['snapp'],
      bodyPhrases: ['اسنپ'],
    ),
    _BrandSpec(
      canonicalName: 'تپسی‌فود',
      topic: DiscountTopic.food,
      senderTokens: ['tapsifood'],
      bodyPhrases: ['تپسیفود', 'تپسی فود'],
    ),
    _BrandSpec(
      canonicalName: 'تپسی‌دکتر',
      topic: DiscountTopic.other,
      senderTokens: ['tapsidoctor'],
      bodyPhrases: ['تپسیدکتر', 'تپسی دکتر'],
    ),
    _BrandSpec(
      canonicalName: 'تپسی',
      topic: DiscountTopic.transport,
      senderTokens: ['tapsi', 'tap30'],
      bodyPhrases: ['تپسی'],
    ),
    _BrandSpec(
      canonicalName: 'ازکی',
      topic: DiscountTopic.insurance,
      senderTokens: ['azki'],
      bodyPhrases: ['ازکی', 'azki.com'],
    ),
    _BrandSpec(
      canonicalName: 'بیمیتو',
      topic: DiscountTopic.insurance,
      senderTokens: ['bimito'],
      bodyPhrases: ['بیمیتو'],
    ),
    _BrandSpec(
      canonicalName: 'بیمه‌بازار',
      topic: DiscountTopic.insurance,
      senderTokens: ['bimebazar', 'bimehbazar'],
      bodyPhrases: ['بیمهبازار', 'بیمه بازار'],
    ),
    _BrandSpec(
      canonicalName: 'بیمه‌دات‌کام',
      topic: DiscountTopic.insurance,
      senderTokens: ['bimeh.com', 'bimehcom'],
      bodyPhrases: ['بیمهداتکام', 'بیمه دات کام', 'bimeh.com'],
    ),
    _BrandSpec(
      canonicalName: 'دیجی‌پی',
      topic: DiscountTopic.shopping,
      senderTokens: ['digipay'],
      bodyPhrases: ['دیجیپی', 'دیجی پی', 'dgpay'],
    ),
    _BrandSpec(
      canonicalName: 'دیجی‌استایل',
      topic: DiscountTopic.shopping,
      senderTokens: ['digistyle'],
      bodyPhrases: ['دیجیاستایل', 'دیجی استایل'],
    ),
    _BrandSpec(
      canonicalName: 'دیجی‌جت',
      topic: DiscountTopic.food,
      senderTokens: ['digijet'],
      bodyPhrases: ['دیجیجت', 'دیجی جت'],
    ),
    _BrandSpec(
      canonicalName: 'دیجی‌کالا',
      topic: DiscountTopic.shopping,
      senderTokens: ['digikala'],
      bodyPhrases: ['دیجیکالا', 'دیجی کالا'],
    ),
    _BrandSpec(
      canonicalName: 'اکالا',
      topic: DiscountTopic.food,
      senderTokens: ['okala'],
      bodyPhrases: ['اکالا'],
    ),
    _BrandSpec(
      canonicalName: 'افق کوروش',
      topic: DiscountTopic.food,
      senderTokens: ['okcs'],
      bodyPhrases: ['افق کوروش'],
    ),
    _BrandSpec(
      canonicalName: 'باسلام',
      topic: DiscountTopic.shopping,
      senderTokens: ['basalam'],
      bodyPhrases: ['باسلام'],
      wordBoundOnly: true,
    ),
    _BrandSpec(
      canonicalName: 'خانومی',
      topic: DiscountTopic.shopping,
      senderTokens: ['khanoumi'],
      bodyPhrases: ['خانومی'],
    ),
    _BrandSpec(
      canonicalName: 'بانی‌مد',
      topic: DiscountTopic.shopping,
      senderTokens: ['banimode'],
      bodyPhrases: ['بانیمد', 'بانی مد'],
    ),
    _BrandSpec(
      canonicalName: 'تکنولایف',
      topic: DiscountTopic.shopping,
      senderTokens: ['technolife'],
      bodyPhrases: ['تکنولایف'],
    ),
    _BrandSpec(
      canonicalName: 'مدیسه',
      topic: DiscountTopic.shopping,
      senderTokens: ['modiseh'],
      bodyPhrases: ['مدیسه'],
    ),
    _BrandSpec(
      canonicalName: 'ترب',
      topic: DiscountTopic.shopping,
      senderTokens: ['torob'],
      bodyPhrases: ['ترب'],
      wordBoundOnly: true,
    ),
    _BrandSpec(
      canonicalName: 'مکتب‌خونه',
      topic: DiscountTopic.digital,
      senderTokens: ['maktabkhooneh'],
      bodyPhrases: ['مکتبخونه', 'مکتب خونه'],
    ),
    _BrandSpec(
      canonicalName: 'فرادرس',
      topic: DiscountTopic.digital,
      senderTokens: ['faradars'],
      bodyPhrases: ['فرادرس'],
    ),
    _BrandSpec(
      canonicalName: 'فیدیبو',
      topic: DiscountTopic.digital,
      senderTokens: ['fidibo'],
      bodyPhrases: ['فیدیبو'],
    ),
    _BrandSpec(
      canonicalName: 'طاقچه',
      topic: DiscountTopic.digital,
      senderTokens: ['taaghche'],
      bodyPhrases: ['طاقچه'],
    ),
    _BrandSpec(
      canonicalName: 'فیلیمو',
      topic: DiscountTopic.digital,
      senderTokens: ['filimo'],
      bodyPhrases: ['فیلیمو'],
    ),
    _BrandSpec(
      canonicalName: 'نماوا',
      topic: DiscountTopic.digital,
      senderTokens: ['namava'],
      bodyPhrases: ['نماوا'],
    ),
    _BrandSpec(
      canonicalName: 'علی‌بابا',
      topic: DiscountTopic.transport,
      senderTokens: ['alibaba'],
      bodyPhrases: ['علیبابا', 'علی بابا'],
    ),
    _BrandSpec(
      canonicalName: 'فلای‌تودی',
      topic: DiscountTopic.transport,
      senderTokens: ['flytoday'],
      bodyPhrases: ['فلایتودی', 'فلای تودی'],
    ),
    _BrandSpec(
      canonicalName: 'جاباما',
      topic: DiscountTopic.transport,
      senderTokens: ['jabama'],
      bodyPhrases: ['جاباما'],
    ),
    _BrandSpec(
      canonicalName: 'ایرانسل',
      topic: DiscountTopic.digital,
      senderTokens: ['irancell', 'mtn'],
      bodyPhrases: ['ایرانسل'],
    ),
    _BrandSpec(
      canonicalName: 'همراه‌اول',
      topic: DiscountTopic.digital,
      senderTokens: ['mci'],
      bodyPhrases: ['همراهاول', 'همراه اول'],
    ),
  ];

  static final RegExp _promoCodeRegex = RegExp(
    r'(?:کد\s*(?:تخفیف|هدیه|کوپن|خرید)?(?:\s+(?:شما|اختصاصی|ویژه))?|کوپن|بن\s*تخفیف|\b(?:voucher|coupon)(?:\s+code)?|\bcode)\s*(?:[:=\-–—]\s*|\s+)([A-Za-z0-9][A-Za-z0-9_-]{2,24})(?![A-Za-z0-9_-]|\.[A-Za-z0-9_-]+)',
    caseSensitive: false,
  );

  static const Set<String> _promoCodeStopwords = {
    'http',
    'https',
    'www',
    '11',
    'code',
    'voucher',
    'coupon',
    'for',
    'with',
    'below',
    'today',
    'expires',
    'off',
    'your',
    'the',
    'and',
  };

  static final RegExp _percentValueRegex = RegExp(
    r'(?:(\d{1,3})\s*[%٪]|[%٪]\s*(\d{1,3})|(?:تخفیف|off)\s*[:=]?\s*(\d{1,3})\s*[%٪]|(\d{1,3})\s*درصد(?:\s*تخفیف)?)',
    caseSensitive: false,
  );

  static final RegExp _monetaryValueRegex = RegExp(
    r'(\d+(?:[,\.]\d+)?)\s*(هزار|میلیون)\s*(?:تومان|تومن|تومانی|تومنی|ریال|ریالی)',
  );

  static final RegExp _urlRegex = RegExp(
    r'(?:https?://[^\s<>"]+|(?<![@\w])(?:[a-z0-9-]+\.)+(?:ir|com|co|st|me|io|app|org|net|link|eu|ly|shop|store|ai|xyz)/[^\s<>"]*)',
    caseSensitive: false,
  );

  static final RegExp _optOutCleanupRegex = RegExp(
    r'(?:\s*(?:لغو\s*(?:ارسال\s*)?(?:[:=]?\s*11)?(?:\S*)|عدم دریافت))+$',
    caseSensitive: false,
  );

  DiscountOffer extract(
    MessageEntity message, {
    DateTime? now,
    bool isPersian = true,
  }) {
    final reference = now ?? DateTime.now();
    final expiry = expiryParser.parse(
      body: message.body,
      receivedAt: message.date,
    );

    final isActive = expiry.hasExpiry
        ? !expiry.isExpiredAt(reference)
        : !message.date.isBefore(reference.subtract(undatedActiveWindow));

    final isExpiringSoon = isActive &&
        expiry.expiresAt != null &&
        !expiry.expiresAt!.isAfter(reference.add(expiringSoonThreshold));

    final compactBody = normalizeText(message.body);
    final spacedBody = normalizeText(message.body, zwnjAsSpace: true);
    final compactAddr = normalizeText(message.address);

    final resolvedBrand = _resolveBrand(
      rawAddress: message.address,
      compactAddr: compactAddr,
      compactBody: compactBody,
      spacedBody: spacedBody,
    );

    final topic = resolvedBrand.topic ?? _inferTopicFromBody(spacedBody);
    final promoCode = _extractPromoCode(message.body);
    final discountValue =
        _extractDiscountValue(spacedBody, isPersian: isPersian);
    final actionUrl = _extractActionUrl(message.body);
    final summary = _cleanSummary(message.body);

    return DiscountOffer(
      message: message,
      brandName: resolvedBrand.brandName,
      topic: topic,
      expiry: expiry,
      isActive: isActive,
      isExpiringSoon: isExpiringSoon,
      summaryText: summary,
      promoCode: promoCode,
      discountValueLabel: discountValue,
      actionUrl: actionUrl,
    );
  }

  ({String brandName, DiscountTopic? topic}) _resolveBrand({
    required String rawAddress,
    required String compactAddr,
    required String compactBody,
    required String spacedBody,
  }) {
    // 1. Check sender tokens first so partner offers keep the sender brand.
    for (final spec in _brandSpecs) {
      for (final token in spec.senderTokens) {
        if (compactAddr.contains(token)) {
          return (brandName: spec.canonicalName, topic: spec.topic);
        }
      }
    }

    // 2. Check body phrases (specific sub-brands ordered first).
    for (final spec in _brandSpecs) {
      for (final phrase in spec.bodyPhrases) {
        final matched = spec.wordBoundOnly
            ? (BankIdentifier.containsWord(compactBody, phrase) ||
                BankIdentifier.containsWord(spacedBody, phrase))
            : (compactBody.contains(phrase) || spacedBody.contains(phrase));
        if (matched) {
          return (brandName: spec.canonicalName, topic: spec.topic);
        }
      }
    }

    final trimmed = rawAddress.trim();
    if (trimmed.isEmpty) {
      return (brandName: 'سایر فروشگاه‌ها', topic: null);
    }
    return (brandName: trimmed, topic: null);
  }

  DiscountTopic _inferTopicFromBody(String spacedBody) {
    if (spacedBody.contains('بیمه') || spacedBody.contains('شخص ثالث')) {
      return DiscountTopic.insurance;
    }
    if (spacedBody.contains('غذا') ||
        spacedBody.contains('رستوران') ||
        spacedBody.contains('سوپرمارکت') ||
        spacedBody.contains('کافه')) {
      return DiscountTopic.food;
    }
    if (spacedBody.contains('پرواز') ||
        spacedBody.contains('بلیط') ||
        spacedBody.contains('هتل') ||
        spacedBody.contains('سفر') ||
        spacedBody.contains('تاکسی')) {
      return DiscountTopic.transport;
    }
    if (spacedBody.contains('دوره') ||
        spacedBody.contains('اموزش') ||
        spacedBody.contains('اشتراک') ||
        spacedBody.contains('کتاب') ||
        spacedBody.contains('فیلم') ||
        spacedBody.contains('اینترنت')) {
      return DiscountTopic.digital;
    }
    if (spacedBody.contains('خرید') ||
        spacedBody.contains('فروشگاه') ||
        spacedBody.contains('ارایشی') ||
        spacedBody.contains('پوشاک') ||
        spacedBody.contains('کفش') ||
        spacedBody.contains('کالا')) {
      return DiscountTopic.shopping;
    }
    return DiscountTopic.other;
  }

  String? _extractPromoCode(String rawBody) {
    // Normalize digits, ZWNJ & strip invisible bidi marks without altering ASCII case.
    final ascii = toEnglishDigits(rawBody)
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll(RegExp(r'[\u200B\u200E\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'), '')
        .replaceAll('\u200C', ' ');

    for (final match in _promoCodeRegex.allMatches(ascii)) {
      final token = (match.group(1) ?? '')
          .replaceAll(RegExp(r'[\.,،;!؟:\)]+$'), '')
          .trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      if (_promoCodeStopwords.contains(lower)) continue;
      // Reject purely short digits like '11' or standalone Jalali years (1390..1499).
      if (RegExp(r'^\d+$').hasMatch(token)) {
        if (token.length < 4) continue;
        final numeric = int.tryParse(token);
        if (numeric != null && numeric >= 1390 && numeric <= 1499) continue;
      }
      if (!RegExp(r'[A-Za-z0-9]{2,}').hasMatch(token)) continue;
      return token;
    }
    return null;
  }

  String? _extractDiscountValue(
    String spacedBody, {
    required bool isPersian,
  }) {
    final pctMatch = _percentValueRegex.firstMatch(spacedBody);
    if (pctMatch != null) {
      final number = pctMatch.group(1) ??
          pctMatch.group(2) ??
          pctMatch.group(3) ??
          pctMatch.group(4);
      final parsed = number != null ? int.tryParse(number) : null;
      if (parsed != null && parsed > 0 && parsed <= 100) {
        return isPersian ? '${toPersianDigits(number!)}٪ تخفیف' : '$number% Off';
      }
    }

    final moneyMatch = _monetaryValueRegex.firstMatch(spacedBody);
    if (moneyMatch != null) {
      final rawNumber = moneyMatch.group(1)!;
      final scale = moneyMatch.group(2)!;
      final isRial =
          spacedBody.substring(moneyMatch.start, moneyMatch.end).contains('ریال');
      if (isPersian) {
        return '${toPersianDigits(rawNumber)} $scale ${isRial ? 'ریال' : 'تومان'}';
      }
      final suffix = scale == 'میلیون' ? 'M' : 'K';
      return '$rawNumber$suffix ${isRial ? 'Rial' : 'Toman'}';
    }

    return null;
  }

  String? _extractActionUrl(String rawBody) {
    final normalizedPrefixCheck = toEnglishDigits(rawBody);
    for (final match in _urlRegex.allMatches(rawBody)) {
      var url = match.group(0) ?? '';
      url = url
          .replaceAll(RegExp(r'[\.,،;؛!؟\)\]}>:\u200E\u200F«»]+$'), '')
          .trim();
      if (url.isEmpty) continue;

      final lookbackStart = match.start >= 20 ? match.start - 20 : 0;
      final prefix = normalizedPrefixCheck.substring(lookbackStart, match.start);
      // Skip carrier/marketing opt-out short links like "لغو 11l.eu/1" without
      // dropping normal URLs near "ساعت 11" or "لغو رایگان سفارش".
      if (RegExp(r'لغو\s*(?:ارسال\s*)?(?:[:=]?\s*11)?\s*$').hasMatch(prefix)) {
        continue;
      }

      if (!url.toLowerCase().startsWith('http://') &&
          !url.toLowerCase().startsWith('https://')) {
        url = 'https://$url';
      }
      final uri = Uri.tryParse(url);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        continue;
      }
      return uri.toString();
    }
    return null;
  }

  String _cleanSummary(String rawBody) {
    final compact = rawBody.replaceAll(RegExp(r'\s+'), ' ').trim();
    return compact.replaceFirst(_optOutCleanupRegex, '').trim();
  }
}
