import 'package:flutter/foundation.dart';

import '../../core/utils/phone_normalizer.dart';
import '../../core/utils/text_normalizer.dart';
import '../entities/custom_rule.dart';
import '../entities/message_entity.dart';
import 'bank_identifier.dart';

/// Result of classifying a single SMS message.
@immutable
class ClassificationResult {
  const ClassificationResult({
    required this.categoryId,
    this.amountRial,
    this.txType,
    this.bankName,
    this.balanceRial,
    this.cardTail,
    this.matchedCustomRuleId,
  });

  /// The primary category ID (e.g. `'bank'`, `'otp'`).
  final String categoryId;

  /// Parsed transaction amount in Rials (bank messages only).
  final int? amountRial;

  /// Credit or debit direction (bank messages only).
  final TransactionType? txType;

  /// Canonical Persian bank name or sender label (bank messages only).
  final String? bankName;

  /// Latest account/card balance in Rials extracted from `مانده` / `موجودی` (bank messages only).
  final int? balanceRial;

  /// Last 4 digits of card/account number when present (e.g. `'4532'`).
  final String? cardTail;

  /// Non-null when [categoryId] was assigned by a user [CustomRule].
  final String? matchedCustomRuleId;

  bool get matchedByCustomRule => matchedCustomRuleId != null;

  @override
  String toString() =>
      'ClassificationResult(cat: $categoryId, bank: $bankName, amount: $amountRial, balance: $balanceRial, card: $cardTail, tx: $txType, rule: $matchedCustomRuleId)';
}

/// Offline rule-based classifier for Iranian SMS messages.
///
/// Classifies messages into one of 12 automatic categories based on
/// user-defined [CustomRule]s first (higher priority than automatic rules),
/// followed by built-in keyword phrases, regex patterns, and sender heuristics.
///
/// Built-in priority: OTP → Bank → Bill → Government → Operator →
/// Order → Travel → Discount → Suspicious → Promo → Unknown.
class MessageClassifier {
  const MessageClassifier();

  /// Classifies a single SMS based on its [body], [senderAddress], and
  /// optional priority-ordered [customRules].
  ClassificationResult classify({
    required String body,
    required String senderAddress,
    List<CustomRule> customRules = const [],
    bool isContact = false,
    String? normalizedSenderAddress,
  }) {
    final text = normalizeText(body);
    final spacedText = normalizeText(body, zwnjAsSpace: true);
    final addr = normalizeText(senderAddress);
    final normPhone = normalizedSenderAddress ?? normalizePhone(senderAddress);

    // ── 0. User Custom Rules (highest automatic priority) ──
    for (final rule in customRules) {
      if (!rule.matches(
        address: senderAddress,
        normalizedAddress: normPhone,
        body: body,
        isContact: isContact,
      )) {
        continue;
      }

      if (rule.targetCategoryId == 'bank') {
        return _extractBankMetadata(
          text: text,
          spacedText: spacedText,
          rawBody: body,
          rawAddress: senderAddress,
          addr: addr,
          matchedCustomRuleId: rule.id,
        );
      }

      return ClassificationResult(
        categoryId: rule.targetCategoryId,
        matchedCustomRuleId: rule.id,
      );
    }

    if (isContact) {
      return const ClassificationResult(categoryId: 'contacts');
    }

    // ── 1. OTP / Verification Code (highest priority) ──
    if (_matchesOtp(text, spacedText)) {
      return const ClassificationResult(categoryId: 'otp');
    }

    // ── 1.5. Strong Phishing / Scam Signals ──
    // Catch phishing attempts even if they impersonate banks, government, or short codes.
    if (_hasStrongPhishingSignal(text, spacedText)) {
      return const ClassificationResult(categoryId: 'suspicious');
    }

    // ── 2. Bank / Financial ──
    final bankResult = _matchesBank(
      text: text,
      spacedText: spacedText,
      addr: addr,
      rawBody: body,
      rawAddress: senderAddress,
    );
    if (bankResult != null) {
      return bankResult;
    }

    // ── 3. Bill / Utility ──
    if (_matchesBill(text, spacedText, addr)) {
      return const ClassificationResult(categoryId: 'bill');
    }

    // ── 4. Government / Public Services ──
    if (!_hasCarrierWalletSignal(text, spacedText, addr) &&
        _matchesGovernment(text, addr)) {
      return const ClassificationResult(categoryId: 'government');
    }

    // ── 5. Telecom Operator ──
    if (_matchesOperator(text, spacedText, addr)) {
      return const ClassificationResult(categoryId: 'operator');
    }

    // ── 6. Order / Delivery ──
    if (_matchesOrder(text, spacedText, addr)) {
      return const ClassificationResult(categoryId: 'order');
    }

    // ── 7. Travel / Booking ──
    if (_matchesTravel(text, spacedText, addr)) {
      return const ClassificationResult(categoryId: 'travel');
    }

    // ── 8. Discount / Coupon ──
    if (_matchesDiscount(text, spacedText)) {
      return const ClassificationResult(categoryId: 'discount');
    }

    // ── 9. Suspicious / Phishing ──
    if (_matchesSuspicious(text, spacedText)) {
      return const ClassificationResult(categoryId: 'suspicious');
    }

    // ── 10. Promotional / Advertising ──
    if (_matchesPromo(text, spacedText, addr)) {
      return const ClassificationResult(categoryId: 'promo');
    }

    // ── Fallback ──
    return const ClassificationResult(categoryId: 'unknown');
  }

  /// Checks whether [word] appears as a standalone token in [text]
  /// (not as a substring inside another word, e.g. "پایا" in "پایان").
  static bool _containsWord(String text, String word) =>
      BankIdentifier.containsWord(text, word);

  // ─────────────────────────── OTP ───────────────────────────

  static const _otpPhrases = [
    'رمز یکبار',
    'رمز يکبار',
    'رمز پویا',
    'رمز پويا',
    'کد تایید',
    'کد تائید',
    'کد فعالسازی',
    'کد فعال سازی',
    'کد احراز',
    'کد ورود',
    'کد تغییر',
    'کد بازیابی',
    'کد عملیات',
    'رمز دوم',
    'رمز عملیات',
    'verification code',
    'your code is',
    'your code:',
    'otp',
    'one-time',
    'one time password',
    'login code',
    'security code',
    'verify code',
    'confirmation code',
    'activation code',
    'auth code',
  ];

  static final _otpRegex = RegExp(
    r'(?:code|کد|رمز)\s*[:=]?\s*\d{4,8}',
    caseSensitive: false,
  );

  bool _matchesOtp(String text, [String? spacedText]) {
    final spaced = spacedText ?? text;
    return _hasAnyPhrase(text, spaced, _otpPhrases) ||
        _otpRegex.hasMatch(text) ||
        _otpRegex.hasMatch(spaced);
  }

  // ─────────────────────────── BANK ───────────────────────────

  /// Core bank transaction/account phrases checked on ZWNJ-normalized text.
  ///
  /// Ambiguous marketing/commerce triggers (`قسط`, `خرید از`, `خرید اینترنتی`)
  /// are excluded here so BNPL installment ads (`قسطی`, `۴قسطه`) and shop
  /// notifications never match `bank` as standalone keywords.
  static const _coreBankPhrases = [
    'واریز',
    'واريز',
    'برداشت',
    'مانده حساب',
    'مانده قابل برداشت',
    'مانده:',
    'موجودی حساب',
    'موجودی کارت',
    'کارت بانک',
    'حساب بانک',
    'تراکنش',
    'انتقال وجه',
    'انتقال کارت',
    'کارت به کارت',
    'ساتنا',
    'سود سپرده',
    'صورتحساب بانک',
    'کسر از حساب',
  ];

  /// Transaction action verbs accepted with a known bank, card tail, or balance.
  static const _bankActionVerbs = [
    'واریز',
    'واريز',
    'برداشت',
    'خرید',
    'خريد',
    'انتقال',
    'کسر',
    'بدهکار',
    'بستانکار',
    'سود سپرده',
    'کارت به کارت',
    'ساتنا',
    'variz',
    'bardasht',
    'deposit',
    'withdraw',
    'credit',
    'debit',
    'purchase',
  ];

  /// Higher-confidence banking verbs allowed to pair with an amount on unknown
  /// numeric senders (excludes generic retail `خرید`/`purchase`/`کسر`).
  static const _bankSpecificActionVerbs = [
    'واریز',
    'واريز',
    'برداشت',
    'انتقال',
    'سود سپرده',
    'کارت به کارت',
    'ساتنا',
    'variz',
    'bardasht',
    'deposit',
    'withdraw',
  ];

  static const _bankMarketingPhrases = [
    'قرعه کشی',
    'نصب اپلیکیشن',
    'جشنواره',
    'جایزه',
  ];

  static const _nonBankWalletOrBnplPhrases = [
    'دیجی پی',
    'دیجیپی',
    'اسنپ پی',
    'اسنپپی',
    'ازکی وام',
    'اسنپ بیمه',
    'اسنپبیمه',
    'کیف پول',
    'جیب جت',
    'جیبجت',
    'زرین پال',
    'زرینپال',
    'زیبال',
    'وندار',
    'ون دار',
    'وندی',
    'پی پینگ',
    'لندو',
    'بیمیتو',
    'بیمه بازار',
    'بیمه دات کام',
    'تپسی دکتر',
    'دیجی کالا',
    'دیجیکالا',
    'سوپرمارکت فوری',
    'dgka.me',
    'dgpay.ir',
    'l.snpy.ir',
    'topickshop',
    'my.irancell.ir',
    'irancell.ir',
    'id=bnpl',
    'بن خرید',
    'بسته اینترنتی',
  ];

  static const _nonBankWalletWordPhrases = [
    'تارا',
    'ازکی',
  ];

  static const _thirdPartyReceiptPhrases = [
    'با تشکر از پرداخت شما',
    'هزینه تراکنش با احتساب',
    'مالیات بر ارزش افزوده',
    'درگاه پرداخت',
    'شماره پیگیری بانکی',
    'سرویس اعتباری',
    'تسویه کنید',
  ];

  static final _missedCallRegex = RegExp(
    r'(?:تعداد\s+\d+\s+تماس|تماس\s+از\s+دست\s+رفته|تماس\s+بی\s*پاسخ|missed\s+call)',
    caseSensitive: false,
  );

  /// Short bank terms checked on word boundaries so substrings like
  /// `پایان` / `دوام` / `شبانه` are excluded.
  static const _bankWordPhrases = [
    'پایا',
    'شبا',
  ];

  /// Multi-word loan phrases checked with word boundaries so BNPL words like
  /// `قسطی`, `قسطه`, `۴قسطه` cannot trigger bank classification.
  static const _bankLoanPhrases = [
    'سررسید قسط',
    'کسر قسط',
    'قسط تسهیلات',
    'قسط وام',
    'پرداخت قسط',
    'اقساط تسهیلات',
    'اقساط وام',
  ];

  static const _carrierWalletTerms = [
    'جیب جت',
    'جیبجت',
    'بسته اینترنت',
    'بسته مکالمه',
    'ترافیک اینترنت',
    'حجم رایگان',
    'حجم باقیمانده',
    'درخواست اعتبار',
    'شارژ',
    'اینترنت رایگان',
    'گیگ اینترنت',
    'گیگابایت',
    'مگابایت',
  ];

  static final _carrierPackageRegex = RegExp(
    r'بسته\s+(?:\S+\s+){0,3}(?:اینترنت|مکالمه)',
  );

  static const _carrierBrands = [
    'ایرانسل',
    'ایرانسل من',
    'irancell',
    'my.irancell.ir',
    'irancell.ir',
    'همراه اول',
    'mci.ir',
    'رایتل',
    'rightel.ir',
    'شاتل موبایل',
  ];

  static const _bnplInstallmentPhrases = [
    'قسطی',
    'قسطه',
    'اقساطی',
  ];

  static final _installmentCountRegex = RegExp(r'\d+\s*قسطه?');

  /// USSD short codes (e.g. `*141*4444#`, `*555*1*4#`) stripped prior to
  /// masked card detection so `*4444#` is never mistaken for card `*4444`.
  static final _ussdCodeRegex = RegExp(r'\*\d[\d*]*#');

  /// Regex matching card numbers like *1234, **1234, ***1234, ****1234
  static final _cardStarRegex = RegExp(r'\*{1,4}(\d{4})(?![\d#])');

  /// Regex matching masked 16-digit PANs like `6037-****-****-4532` or `603799******4532`.
  static final _maskedPanRegex = RegExp(
    r'\b\d{4,6}[-\s*]*(?:\*{2,6}|x{2,6})(?:[-\s*]*(?:\*{2,6}|x{2,6}))?[-\s*]*(\d{4})\b',
    caseSensitive: false,
  );

  /// Regex for unitless labeled/action bank amounts used by Iranian banks that
  /// omit `ریال`/`تومان` (e.g. `برداشت2,200,000`, `انتقال:27,018,000-`,
  /// `خریداينترنتي:409,200-`, `سود سهام عدالت:10,599,733+`).
  static final _unitlessActionAmountRegex = RegExp(
    r'(?:واریز|واريز|(?<!قابل\s)برداشت|خرید(?:\s*اینترنتی|اینترنتی)?|خريد(?:\s*اینترنتی|اینترنتی)?|انتقال(?:\s*وجه|\s*به)?|کسر|پرداخت|مبلغ|سود(?:\s+سهام(?:\s+عدالت)?|\s+سپرده)?|variz|bardasht|deposit|withdraw|purchase)\s*[:=\-]?\s*([+-]?)\s*(\d{1,3}(?:,\d{3})+|\d{4,12})\s*([+-]?)(?![0-9,:/]|\-\d{1,2}:\d{2})',
    caseSensitive: false,
  );

  /// Higher-confidence unitless bank-only action amounts accepted when classifying
  /// unknown numeric senders without explicit `ریال`/`تومان` units.
  static final _unitlessBankActionRegex = RegExp(
    r'(?:واریز|واريز|(?<!قابل\s)برداشت|انتقال(?:\s*وجه|\s*به)?|سود(?:\s+سهام(?:\s+عدالت)?|\s+سپرده)|variz|bardasht|deposit|withdraw)\s*[:=\-]?\s*[+-]?\s*(\d{1,3}(?:,\d{3})+|\d{4,12})\s*[+-]?(?![0-9,:/]|\-\d{1,2}:\d{2})',
    caseSensitive: false,
  );

  /// Regex for standalone signed unitless amounts (e.g. `+250,000`, `-250,000`,
  /// `-39,913,104`, `435,000-`) used by banks without currency words or verbs.
  /// Excludes dates/times (`051001-12:13`, `1405/9/25-8:36`) and phone numbers.
  static final _unitlessSignedAmountRegex = RegExp(
    r'(?:^|[\s:؛;])(?:([+-])\s*(\d{1,3}(?:,\d{3})+|\d{4,10})(?![0-9,:/.\-])|(\d{1,3}(?:,\d{3})+|\d{4,10})\s*([+-])(?=$|[\s,.;؛]))',
  );

  /// Regex matching masked 16-digit PAN like `6037-****-****-4532` or `کارت 4532` / `کارت1882*`
  static final _cardKeywordRegex = RegExp(
    r'(?:\b\d{4,6}[-\s*]*(?:\*{2,6}|x{2,6})(?:[-\s*]*(?:\*{2,6}|x{2,6}))?[-\s*]*(\d{4})\b|(?:کارت|حساب)\s*[:=]?\s*\*?(\d{4})\*?(?!\d|[-\s*]*[\*x]{2,}|\s*(?:ریال|ريال|تومان|تومن)))',
    caseSensitive: false,
  );

  /// Regex for Rial/Toman amounts like "1,500,000 ریال", "1/500/000 ریال",
  /// "2,500,000- ریال", or "150,000 تومان". Slash separator requires exact
  /// 3-digit groups so Jalali dates (`1405/09/15`) never parse as amounts.
  static final _amountRegex = RegExp(
    r'(?:مبلغ|مقدار|مبلغ:?)?\s*([+-]?)\s*([0-9][0-9,\.]*(?:/\d{3})*)\s*([+-]?)\s*(?:ریال|ريال|تومان|تومن|rials?|tomans?)',
    caseSensitive: false,
  );

  /// Regex extracting balance after `مانده` / `موجودی` (with optional trailing Rial/Toman).
  static final _balanceRegex = RegExp(
    r'(?:مانده(?:\s+(?:حساب|قابل\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی(?:\s+(?:حساب|کارت|قابل\s+برداشت|فعلی|قبلی|کل)){0,2}|balance(?:\s+available)?|available\s+balance|bal)\s*[:=\-]?\s*([0-9][0-9,\.]*(?:/\d{3})*)(?:\s*(ریال|ريال|تومان|تومن|rials?|tomans?))?',
    caseSensitive: false,
  );

  /// Standalone numeric balance cue (`مانده 12,000,000` or `موجودی حساب 500000`)
  /// without false-matching non-financial stock text (`موجودی کالا: 5 عدد`).
  static final _strongBalanceCueRegex = RegExp(
    r'(?:(?:مانده(?:\s+(?:حساب|قابل\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی\s+(?:حساب|کارت|قابل\s+برداشت|فعلی|قبلی|کل)|balance(?:\s+available)?|available\s+balance|bal)\s*[:=\-]?\s*[0-9][0-9,\./]*|موجودی\s*[:=\-]?\s*[0-9][0-9,\./]*\s*(?:ریال|ريال|تومان|تومن|rials?|tomans?))',
    caseSensitive: false,
  );

  bool _hasAnyPhrase(String text, String spacedText, List<String> phrases) {
    for (final phrase in phrases) {
      if (text.contains(phrase) || spacedText.contains(phrase)) return true;
    }
    return false;
  }

  bool _hasAnyWordPhrase(
    String text,
    String spacedText,
    List<String> phrases,
  ) {
    for (final word in phrases) {
      if (_containsWord(text, word) || _containsWord(spacedText, word)) {
        return true;
      }
    }
    return false;
  }

  static const _promoOptOutPhrases = [
    'لغو11',
    'لغو 11',
    'لغو ارسال',
    'عدم دریافت',
    'unsubscribe',
    'unsub',
  ];

  static final _promoOptOutRegex = RegExp(r'لغو\s*[:=]?\s*11');

  bool _hasPromoOptOut(String text, String spacedText) {
    return _hasAnyPhrase(text, spacedText, _promoOptOutPhrases) ||
        _promoOptOutRegex.hasMatch(text) ||
        _promoOptOutRegex.hasMatch(spacedText);
  }

  bool _hasInstallmentAd(String text, String spacedText) {
    if (_hasAnyPhrase(text, spacedText, _bnplInstallmentPhrases)) return true;
    return _installmentCountRegex.hasMatch(text) ||
        _installmentCountRegex.hasMatch(spacedText);
  }

  /// Strong balance cue explicitly mentioning `مانده`, `موجودی حساب/کارت`, or `balance`.
  /// Excludes bare `موجودی 170 تومن` so shop loyalty promos cannot bypass opt-out guards.
  static final _strongAccountBalanceCueRegex = RegExp(
    r'(?:مانده(?:\s+(?:حساب|قابل\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی\s+(?:حساب|کارت|قابل\s+برداشت|فعلی|قبلی|کل)|balance(?:\s+available)?|available\s+balance|bal)\s*[:=\-]?\s*[0-9][0-9,\./]*',
    caseSensitive: false,
  );

  bool _hasCarrierWalletSignal(String text, String spacedText, String addr) {
    if (_hasAnyPhrase(text, spacedText, const [
      'جیب جت',
      'جیبجت',
      'id=bnpl',
      'بسته اینترنتی',
    ])) {
      return true;
    }
    final hasOperatorBrand = _hasAnyPhrase(text, spacedText, _carrierBrands) ||
        _operatorSenders.any((s) => addr == s || addr.startsWith('$s '));
    if (!hasOperatorBrand) return false;
    return _hasAnyPhrase(text, spacedText, _carrierWalletTerms) ||
        _carrierPackageRegex.hasMatch(text) ||
        _carrierPackageRegex.hasMatch(spacedText);
  }

  bool _hasNonBankWalletOrBnplSignal(String text, String spacedText) {
    return _hasAnyPhrase(text, spacedText, _nonBankWalletOrBnplPhrases) ||
        _hasAnyWordPhrase(text, spacedText, _nonBankWalletWordPhrases);
  }

  bool _hasThirdPartyReceiptSignal(String text, String spacedText) {
    return _hasAnyPhrase(text, spacedText, _thirdPartyReceiptPhrases);
  }

  static String _stripUssdCodes(String input) =>
      input.replaceAll(_ussdCodeRegex, ' ');

  bool _hasCardSignal(String text, String spacedText) {
    final safeText = _stripUssdCodes(text);
    final safeSpaced = _stripUssdCodes(spacedText);
    return _cardStarRegex.hasMatch(safeText) ||
        _cardKeywordRegex.hasMatch(safeText) ||
        _cardKeywordRegex.hasMatch(safeSpaced);
  }

  static int? _parsePositiveAmountDigits(RegExpMatch match) {
    final rawAmount =
        (match.group(2) ?? '').replaceAll(RegExp(r'[,\./]+$'), '');
    final cleanedAmount = rawAmount.replaceAll(RegExp(r'[,\./]'), '');
    final amount = int.tryParse(cleanedAmount);
    if (amount == null || amount <= 0) return null;
    return amount;
  }

  bool _hasUnitlessBankActionAmount(String text, String spacedText) {
    return _unitlessBankActionRegex.hasMatch(text) ||
        _unitlessBankActionRegex.hasMatch(spacedText);
  }

  static bool _isLikelyPhoneDigits(String rawDigits) {
    if (rawDigits.contains(',')) return false;
    return (rawDigits.startsWith('98') && rawDigits.length >= 11) ||
        (rawDigits.startsWith('09') && rawDigits.length == 11);
  }

  bool _hasPositiveAmountSignal(String text, String spacedText) {
    return _amountRegex
            .allMatches(text)
            .any((m) => _parsePositiveAmountDigits(m) != null) ||
        _amountRegex
            .allMatches(spacedText)
            .any((m) => _parsePositiveAmountDigits(m) != null);
  }

  bool _hasNonBankShopSignal(String text, String spacedText) {
    return _hasAnyPhrase(text, spacedText, const [
      'کد رهگیری',
      'کد پیگیری',
      'مرسوله',
      'بسته پستی',
      'تیپاکس',
    ]);
  }

  ClassificationResult? _matchesBank({
    required String text,
    required String spacedText,
    required String addr,
    required String rawBody,
    required String rawAddress,
  }) {
    final knownBank = BankIdentifier.matchKnownBank(
      normalizedText: text,
      spacedText: spacedText,
      normalizedAddress: addr,
    );
    final senderHasBankWord = _containsWord(addr, 'بانک');
    final isKnownOrNamedBank = knownBank != null || senderHasBankWord;

    final hasCard = _hasCardSignal(text, spacedText);
    final hasBalance = _balanceRegex.hasMatch(text) ||
        _balanceRegex.hasMatch(spacedText);
    final hasStrongBalance = _strongBalanceCueRegex.hasMatch(text) ||
        _strongBalanceCueRegex.hasMatch(spacedText);
    final hasStrongAccountBalance =
        _strongAccountBalanceCueRegex.hasMatch(text) ||
            _strongAccountBalanceCueRegex.hasMatch(spacedText);
    final hasAmount = _hasPositiveAmountSignal(text, spacedText);
    final hasCoreBankPhrase = _hasAnyPhrase(text, spacedText, _coreBankPhrases) ||
        _hasAnyWordPhrase(text, spacedText, _bankWordPhrases);
    final hasLoanPhrase =
        _hasAnyWordPhrase(text, spacedText, _bankLoanPhrases);
    final hasActionVerb =
        _hasAnyPhrase(text, spacedText, _bankActionVerbs) ||
            _hasAnyWordPhrase(text, spacedText, _bankWordPhrases);
    final hasBankSpecificAction =
        _hasAnyPhrase(text, spacedText, _bankSpecificActionVerbs) ||
            _hasAnyWordPhrase(text, spacedText, _bankWordPhrases);

    // 0. Missed-call notifications belong in Operator, never Bank.
    if (!hasCard &&
        !hasStrongAccountBalance &&
        (_missedCallRegex.hasMatch(text) ||
            _missedCallRegex.hasMatch(spacedText))) {
      return null;
    }

    // 1. Carrier credit/wallet promos (e.g. JibJet, my.irancell.ir) and
    // third-party payment receipts ("با تشکر از پرداخت شما ... ازطریق بانک X")
    // must not enter Bank unless backed by a masked card or bank account balance.
    if (!hasCard &&
        !hasStrongAccountBalance &&
        (_hasCarrierWalletSignal(text, spacedText, addr) ||
            _hasThirdPartyReceiptSignal(text, spacedText) ||
            _hasNonBankWalletOrBnplSignal(text, spacedText))) {
      return null;
    }

    // 2. Promo opt-out guard (لغو11 / لغو۱۱ / لغو ارسال):
    // Require concrete bank evidence (card, or known-bank tx / account balance)
    // so shop loyalty texts like "موجودی 170 تومن ... لغو11" never enter Bank.
    final hasPromoOptOut = _hasPromoOptOut(text, spacedText);
    final hasRealTxEvidence = hasAmount || hasStrongBalance || hasCard;
    if (hasPromoOptOut) {
      if (!hasRealTxEvidence) return null;
      final strongBankOptOutOverride = hasCard ||
          (isKnownOrNamedBank &&
              ((hasAmount && hasActionVerb) || hasStrongAccountBalance));
      if (!strongBankOptOutOverride) return null;
    }

    // 3. Marketing / lottery / raffle promos (e.g. "با خرید هر شارژ ... قرعه کشی جایزه")
    // never belong in Bank unless backed by a real masked card or bank balance.
    if (!hasCard &&
        !hasStrongAccountBalance &&
        _hasAnyPhrase(text, spacedText, _bankMarketingPhrases)) {
      return null;
    }

    var isBank = false;
    if (isKnownOrNamedBank) {
      isBank = hasCoreBankPhrase ||
          hasLoanPhrase ||
          hasBalance ||
          hasCard ||
          hasAmount;
    } else {
      // Unknown/numeric short code: guard against BNPL ads, discount offers, and order confirmations
      // unless accompanied by a real bank card or explicit account balance.
      final hasCommercialConflict = _hasInstallmentAd(text, spacedText) ||
          _matchesDiscount(text, spacedText) ||
          _hasNonBankShopSignal(text, spacedText);
      if (hasCommercialConflict && !hasCard && !hasStrongAccountBalance) {
        return null;
      }

      // Accept genuine short numeric-sender bank SMS (>= 2 distinct bank signals):
      // A) Bank-specific action verb + currency or unitless bank amount
      final actionPlusAmount =
          (hasBankSpecificAction && hasAmount) ||
              _hasUnitlessBankActionAmount(text, spacedText);
      // B) Explicit bank balance cue (مانده <digits> / موجودی حساب <digits>)
      final balanceSignal = hasStrongAccountBalance;
      // C) Masked card / account + amount, balance, or bank action
      final cardPlusBankEvidence =
          hasCard && (hasAmount || hasBalance || hasActionVerb || hasCoreBankPhrase);
      // D) Core/loan bank term + currency or balance
      final coreOrLoanPlusMoney =
          (hasCoreBankPhrase || hasLoanPhrase) && (hasAmount || hasBalance);

      isBank = actionPlusAmount ||
          balanceSignal ||
          cardPlusBankEvidence ||
          coreOrLoanPlusMoney;
    }

    if (!isBank) return null;

    return _extractBankMetadata(
      text: text,
      spacedText: spacedText,
      rawBody: rawBody,
      rawAddress: rawAddress,
      addr: addr,
      knownBank: knownBank,
    );
  }

  /// Extracts structured financial metadata for messages assigned to `'bank'`
  /// (either automatically or via a user [CustomRule]).
  ClassificationResult extractBankMetadata({
    required String body,
    required String senderAddress,
    String? matchedCustomRuleId,
  }) {
    final text = normalizeText(body);
    final spacedText = normalizeText(body, zwnjAsSpace: true);
    final addr = normalizeText(senderAddress);
    return _extractBankMetadata(
      text: text,
      spacedText: spacedText,
      rawBody: body,
      rawAddress: senderAddress,
      addr: addr,
      matchedCustomRuleId: matchedCustomRuleId,
    );
  }

  ClassificationResult _extractBankMetadata({
    required String text,
    required String spacedText,
    required String rawBody,
    required String rawAddress,
    required String addr,
    String? knownBank,
    String? matchedCustomRuleId,
  }) {
    final resolvedKnown = knownBank ??
        BankIdentifier.matchKnownBank(
          normalizedText: text,
          spacedText: spacedText,
          normalizedAddress: addr,
        );
    final tx = _parseTransaction(spacedText);
    final balanceRial = _parseBalance(spacedText);
    final cardTail = _parseCardTail(spacedText);
    final bankName = resolvedKnown ??
        BankIdentifier.resolveBankName(rawBody: rawBody, rawAddress: rawAddress);

    return ClassificationResult(
      categoryId: 'bank',
      amountRial: tx?.amountRial,
      txType: tx?.txType,
      bankName: bankName,
      balanceRial: balanceRial,
      cardTail: cardTail,
      matchedCustomRuleId: matchedCustomRuleId,
    );
  }

  // ─────────────────────────── BILL ───────────────────────────

  static const _billPhrases = [
    'قبض',
    'اببها',
    'برقبها',
    'گازبها',
    'تلفن ثابت',
    'عوارض',
    'شناسه قبض',
    'شناسه پرداخت',
    'بدهی قبض',
    'مبلغ قبض',
    'قبوض',
    'صورتحساب برق',
    'صورتحساب اب',
    'صورتحساب گاز',
    'صورتحساب تلفن',
    'خلافی خودرو',
    'عوارض خودرو',
    'بیمه شخص ثالث',
    'جریمه',
  ];

  bool _matchesBill(String text, String spacedText, String addr) {
    final hasBillIdentifier = _hasAnyPhrase(text, spacedText, const [
      'شناسه قبض',
      'شناسه پرداخت',
    ]);
    if (!hasBillIdentifier &&
        (_hasPromoOptOut(text, spacedText) ||
            _matchesDiscount(text, spacedText) ||
            _hasInstallmentAd(text, spacedText))) {
      return false;
    }
    return _hasAnyPhrase(text, spacedText, _billPhrases);
  }

  // ────────────────────── GOVERNMENT ──────────────────────────

  static const _govPhrases = [
    'سامانه ثنا',
    'قوه قضاییه',
    'قوه قضائیه',
    'ابلاغیه',
    'سازمان ثبت',
    'ثبت احوال',
    'اداره مالیات',
    'سازمان مالیاتی',
    'مالیات بر ارزش',
    'بیمه تامین',
    'تامین اجتماعی',
    'سازمان بهزیستی',
    'سجام',
    'کد بورسی',
    'نیروی انتظامی',
    'پلیس فتا',
    'ناجا',
    'سازمان سنجش',
    'وزارت',
    'فرمانداری',
    'استانداری',
    'شهرداری',
    'دادگاه',
    'دادسرا',
    'پزشکی قانونی',
    'سازمان بورس',
    'بانک مرکزی',
    'سازمان امور',
  ];

  static const _govWordPhrases = [
    'ثنا',
  ];

  static const _govSenders = [
    'adliran', 'sana', 'epolice', 'dolat', 'gov', 'sanjesh', 'shahrdari',
  ];

  static const _govShortCodes = [
    '141', '110', '112', '114', '115', '123', '125',
  ];

  bool _matchesGovernment(String text, String addr) {
    for (final phrase in _govPhrases) {
      if (text.contains(phrase)) return true;
    }
    for (final word in _govWordPhrases) {
      if (_containsWord(text, word)) return true;
    }
    for (final sender in _govSenders) {
      if (_containsWord(addr, sender)) return true;
    }
    for (final code in _govShortCodes) {
      if (addr == code) return true;
    }
    return false;
  }

  // ─────────────────────── OPERATOR ──────────────────────────

  static const _operatorPhrases = [
    'ایرانسل',
    'irancell.ir',
    'my.irancell.ir',
    'جیب جت',
    'جیبجت',
    'همراه اول',
    'رایتل',
    'شاتل موبایل',
    'بسته اینترنت',
    'بسته مکالمه',
    'ترافیک اینترنت',
    'حجم باقیمانده',
    'حجم رایگان',
    'شارژ',
    'اعتبار حساب',
    'اعتبار شما',
    'مگابایت',
    'گیگابایت',
    'مکالمه رایگان',
    'سرویس پیامکی',
    'سرویس ارزش',
    'خط اختصاصی',
    'مخابرات',
    'تماس از دست رفته',
    'تماس بی پاسخ',
    'missed call',
  ];

  static const _operatorSenders = [
    'irancell', 'mci', 'mtn', 'rightel', 'shatel',
    '100', '1000', '2000',
  ];

  bool _matchesOperator(String text, String spacedText, String addr) {
    if (_hasAnyPhrase(text, spacedText, _operatorPhrases) ||
        _missedCallRegex.hasMatch(text) ||
        _missedCallRegex.hasMatch(spacedText)) {
      return true;
    }
    for (final sender in _operatorSenders) {
      if (addr == sender || addr.startsWith('$sender ')) return true;
    }
    return false;
  }

  // ─────────────────────── ORDER ─────────────────────────────

  static const _orderPhrases = [
    'سفارش',
    'مرسوله',
    'بسته پستی',
    'ارسال بسته',
    'تحویل بسته',
    'کد رهگیری',
    'کد پیگیری',
    'پست پیشتاز',
    'تیپاکس',
    'پست سفارشی',
    'مرجوعی',
    'بازگشت مرسوله',
    'tracking',
    'ارسال شد',
    'تحویل داده شد',
    'در حال ارسال',
    'در مسیر تحویل',
    'ارسال از انبار',
    'صندوق پستی',
  ];

  static const _orderSenders = [
    'digikala', 'snappfood', 'tap30', 'divar', 'basalam',
    'torob', 'emalls', 'bamilo', 'takhfifan', 'netbarg',
    'snappbox', 'snappexpress', 'alopeyk', 'miare', 'post',
    'tipax',
  ];

  bool _matchesOrder(String text, String spacedText, String addr) {
    if (_hasAnyPhrase(text, spacedText, _orderPhrases)) return true;
    for (final sender in _orderSenders) {
      if (addr.contains(sender)) return true;
    }
    return false;
  }

  // ─────────────────────── TRAVEL ────────────────────────────

  static const _travelPhrases = [
    'پرواز',
    'بلیط هواپیما',
    'بلیط قطار',
    'بلیط اتوبوس',
    'رزرو هتل',
    'اقامتگاه',
    'فرودگاه',
    'ترمینال',
    'گیت پرواز',
    'بوردینگ',
    'boarding',
    'check-in',
    'چک-این',
    'ویزا',
    'پاسپورت',
    'گذرنامه',
  ];

  static const _travelSenders = [
    'alibaba', 'flytoday', 'snapptrip', 'trip.com',
    'jabama', 'shab.ir', 'hotelyar', 'iran air',
    'mahan', 'kish air', 'aseman', 'ata', 'caspian',
    'meraj', 'taban', 'varesh', 'zagros', 'qeshm air',
    'safarme', 'flightio', 'ghasedak24', 'charter',
    'safar724', 'mrbilit',
  ];

  bool _matchesTravel(String text, String spacedText, String addr) {
    if (_hasAnyPhrase(text, spacedText, _travelPhrases)) return true;
    for (final sender in _travelSenders) {
      if (addr.contains(sender)) return true;
    }
    return false;
  }

  // ─────────────────────── DISCOUNT ──────────────────────────

  static const _discountPhrases = [
    'کد تخفیف',
    'کوپن',
    'voucher',
    'coupon',
    'درصد تخفیف',
    'تخفیف ویژه',
    'بن تخفیف',
    'بن خرید',
    'اعتبار هدیه',
    'هدیه تخفیف',
  ];

  /// Matches "50% off", "۳۰٪ تخفیف", "%40تخفیف", or "تخفیف ۸۲%".
  static final _discountPercentRegex = RegExp(
    r'(?:\d{1,3}\s*[%٪]\s*(?:off|تخفیف)|[%٪]\s*\d{1,3}\s*(?:off|تخفیف)|(?:off|تخفیف)\s*[:=]?\s*\d{1,3}\s*[%٪])',
    caseSensitive: false,
  );

  /// Matches Toman/Rial discount amounts like "۵۰ هزار تومان تخفیف" or "تخفیف ۱۰۰ هزار تومانی".
  static final _discountAmountPhraseRegex = RegExp(
    r'(?:\d+\s*(?:هزار|میلیون)\s*(?:تومان|تومن|تومانی|تومنی|ریال|ریالی)\s*(?:تخفیف|هدیه)|تخفیف\s+\d+\s*(?:هزار|میلیون)\s*(?:تومان|تومن|تومانی|تومنی|ریال|ریالی))',
  );

  /// Matches promo codes in messages that mention تخفیف/off even without literal "کد تخفیف".
  static final _explicitPromoCodeRegex = RegExp(
    r'(?:کد|code)\s*[:=]\s*[a-z0-9][a-z0-9_-]{2,}',
    caseSensitive: false,
  );

  bool _matchesDiscount(String text, [String? spacedText]) {
    final spaced = spacedText ?? text;
    if (_hasAnyPhrase(text, spaced, _discountPhrases)) return true;
    if (_discountPercentRegex.hasMatch(text) ||
        _discountPercentRegex.hasMatch(spaced)) {
      return true;
    }
    if (_discountAmountPhraseRegex.hasMatch(text) ||
        _discountAmountPhraseRegex.hasMatch(spaced)) {
      return true;
    }
    return (text.contains('تخفیف') || spaced.contains('تخفیف')) &&
        (_explicitPromoCodeRegex.hasMatch(text) ||
            _explicitPromoCodeRegex.hasMatch(spaced));
  }

  // ─────────────────────── SUSPICIOUS ────────────────────────

  /// High-confidence phishing signals checked before bank/government rules.
  static const _strongPhishingPhrases = [
    'برنده شدید',
    'برنده شده اید',
    'حساب شما مسدود',
    'برای جلوگیری از مسدود',
    'فیشینگ',
    'ارز دیجیتال رایگان',
    'سرمایهگذاری با سود',
    'سود تضمینی',
    'درامد میلیونی',
    'درامد روزانه',
    'کلیک کنید',
    'click here',
  ];

  static const _suspiciousPhrases = [
    ..._strongPhishingPhrases,
    'جایزه',
    'حساب مسدود',
    'بروزرسانی اطلاعات',
    'کسب درامد',
  ];

  /// Short links often used for phishing
  static final _suspiciousLinkRegex = RegExp(
    r'https?://(?:bit\.ly|goo\.gl|t\.co|is\.gd|rb\.gy|tinyurl\.com|v\.gd|ow\.ly)/\S+',
    caseSensitive: false,
  );

  bool _hasStrongPhishingSignal(String text, [String? spacedText]) {
    final spaced = spacedText ?? text;
    if (_hasAnyPhrase(text, spaced, _strongPhishingPhrases)) return true;
    if (_suspiciousLinkRegex.hasMatch(text) ||
        _suspiciousLinkRegex.hasMatch(spaced)) {
      const urgency = ['فوری', 'urgent', 'اکنون', 'سریع', 'همین الان', 'مسدود', 'ابلاغیه'];
      return _hasAnyPhrase(text, spaced, urgency);
    }
    return false;
  }

  bool _matchesSuspicious(String text, [String? spacedText]) {
    final spaced = spacedText ?? text;
    if (_hasAnyPhrase(text, spaced, _suspiciousPhrases)) return true;
    return _suspiciousLinkRegex.hasMatch(text) ||
        _suspiciousLinkRegex.hasMatch(spaced);
  }

  // ─────────────────────── PROMO ─────────────────────────────

  static const _promoPhrases = [
    'تبلیغ',
    'پیشنهاد ویژه',
    'فروش ویژه',
    'جشنواره',
    'حراج',
    'فروش فوقالعاده',
    'فروش فوق العاده',
    'عضویت',
    'معرفی محصول',
    'ارسال رایگان',
    'نصب اپلیکیشن',
    'دانلود',
    'ثبت نام رایگان',
    'لغو ارسال 11',
    'opt out',
    'opt-out',
    'بازاریابی',
    'همکاری در فروش',
    'نمایندگی',
  ];

  bool _matchesPromo(String text, String spacedText, String addr) {
    if (_hasPromoOptOut(text, spacedText) ||
        _hasAnyPhrase(text, spacedText, _promoPhrases)) {
      return true;
    }
    // Senders that are known promo channels
    if (addr.length <= 8 && RegExp(r'^\d+$').hasMatch(addr) && !_isKnownGovNumber(addr)) {
      // 4-8 digit short codes that aren't known gov/bank are often promo
      // But we can't be sure, so only flag if body also hints at marketing
      if (text.contains('خرید') || text.contains('فروش') || text.contains('محصول')) {
        return true;
      }
    }
    return false;
  }

  bool _isKnownGovNumber(String addr) {
    const govNumbers = {'110', '112', '114', '115', '123', '125', '141'};
    return govNumbers.contains(addr);
  }

  // ─────────────────── TRANSACTION PARSER ────────────────────

  // Normalized forms (Alef Madda `آ` is mapped to `ا` by `normalizeText`).
  static const _nonExecutedTxPhrases = [
    'ناموفق',
    'لغو شده',
    'تراکنش لغو',
    'انجام نشد',
    'عدم انجام',
    'موجودی کافی نیست',
    'سقف انتقال',
    'سقف تراکنش',
    'یاداور',
    'یاداوری',
    'unsuccessful',
    'failed',
    'declined',
    'cancelled',
    'canceled',
  ];

  static final _balanceKeywordRegex = RegExp(
    r'(?:مانده|موجودی|balance|\bbal\b)',
    caseSensitive: false,
  );

  static final _clauseBoundaryRegex = RegExp(
    r'(?:[\n\r;؛|،]|\.\s|(?:ریال|ريال|تومان|تومن|rials?|tomans?)(?=\s|$|[.,;:،؛|])|(?:واریز|واريز|(?<!قابل\s)برداشت|خرید|خريد|انتقال|پرداخت|کسر|variz|bardasht|deposit|withdraw|purchase|debit|credit))',
    caseSensitive: false,
  );

  bool _isPrecededByBalanceCue(String text, int matchStart) {
    final windowStart = matchStart >= 36 ? matchStart - 36 : 0;
    var prefix = text.substring(windowStart, matchStart);

    // Clamp to the current clause (note: `normalizeText` collapses newlines to
    // spaces, so stopping at a prior currency token keeps line-1 balances from
    // suppressing a separate transaction amount on line 2).
    final clauseBoundary = _clauseBoundaryRegex.allMatches(prefix).lastOrNull;
    if (clauseBoundary != null) {
      prefix = prefix.substring(clauseBoundary.end);
    }

    return _balanceKeywordRegex.hasMatch(prefix);
  }

  _TransactionInfo? _parseTransaction(String text) {
    // Ignore failed, cancelled, reminder, limit, or marketing-only notices so
    // they do not distort cashflow totals while still preserving balanceRial.
    for (final phrase in _nonExecutedTxPhrases) {
      if (text.contains(phrase)) return null;
    }

    // Detect direction
    TransactionType? txType;
    if (text.contains('واریز') ||
        text.contains('واريز') ||
        text.contains('دریافت') ||
        text.contains('بستانکار') ||
        text.contains('برگشت وجه') ||
        text.contains('سود سپرده') ||
        text.contains('سود سهام') ||
        text.contains('variz') ||
        text.contains('deposit') ||
        text.contains('credit')) {
      txType = TransactionType.credit;
    } else if (text.contains('برداشت') ||
        text.contains('خرید') ||
        text.contains('خريد') ||
        text.contains('بدهکار') ||
        text.contains('کسر') ||
        text.contains('انتقال') ||
        text.contains('پرداخت') ||
        text.contains('کارت به کارت') ||
        text.contains('کارمزد') ||
        text.contains('bardasht') ||
        text.contains('withdraw') ||
        text.contains('debit') ||
        text.contains('purchase')) {
      txType = TransactionType.debit;
    }

    // Tier 1: Explicit currency-unit amount (`ریال` / `تومان` / `Rial` / `Toman`).
    final matches = _amountRegex
        .allMatches(text)
        .where((m) => _parsePositiveAmountDigits(m) != null)
        .toList();
    if (matches.isNotEmpty) {
      RegExpMatch? selectedMatch;
      for (final m in matches) {
        if (!_isPrecededByBalanceCue(text, m.start)) {
          selectedMatch = m;
          break;
        }
      }

      // Balance-only messages (including labels like "مانده قابل برداشت:")
      // should populate balanceRial only, never amountRial/txType.
      if (selectedMatch == null) {
        return null;
      }
      final match = selectedMatch;

      final amount = _parsePositiveAmountDigits(match);
      if (amount == null) return null;

      final signPrefix = match.group(1) ?? '';
      final signSuffix = match.group(3) ?? '';

      // Fallback direction from inline +/- sign (e.g. Bank Melli `2,500,000- ریال`)
      if (txType == null) {
        if (signPrefix == '-' || signSuffix == '-') {
          txType = TransactionType.debit;
        } else if (signPrefix == '+' || signSuffix == '+') {
          txType = TransactionType.credit;
        }
      }

      // If unit is Toman, convert to Rial
      final unitPart = text.substring(match.start, match.end).toLowerCase();
      final isToman = unitPart.contains('تومان') ||
          unitPart.contains('تومن') ||
          unitPart.contains('toman');
      final amountRial = isToman ? amount * 10 : amount;

      return _TransactionInfo(
        amountRial: amountRial,
        txType: txType,
      );
    }

    // Tier 2: Unitless bank action/label amount (defaults to Rials in Iranian bank SMS),
    // e.g. `برداشت2,200,000`, `انتقال:27,018,000-`, `خریداينترنتي:409,200-`, `سود سهام عدالت:10,599,733+`.
    for (final m in _unitlessActionAmountRegex.allMatches(text)) {
      if (_isPrecededByBalanceCue(text, m.start)) continue;
      final rawDigits = m.group(2) ?? '';
      if (_isLikelyPhoneDigits(rawDigits)) continue;
      final amount = int.tryParse(rawDigits.replaceAll(',', ''));
      if (amount == null || amount <= 0) continue;

      final signPrefix = m.group(1) ?? '';
      final signSuffix = m.group(3) ?? '';
      var resolvedTxType = txType;
      if (resolvedTxType == null) {
        if (signPrefix == '-' || signSuffix == '-') {
          resolvedTxType = TransactionType.debit;
        } else if (signPrefix == '+' || signSuffix == '+') {
          resolvedTxType = TransactionType.credit;
        }
      }
      if (resolvedTxType == null) continue;
      return _TransactionInfo(
        amountRial: amount,
        txType: resolvedTxType,
      );
    }

    // Tier 3: Unitless signed amount on its own token/line (defaults to Rials),
    // e.g. `+250,000`, `-250,000`, `-39,913,104`, `435,000-`.
    for (final m in _unitlessSignedAmountRegex.allMatches(text)) {
      if (_isPrecededByBalanceCue(text, m.start)) continue;
      final sign = m.group(1) ?? m.group(4) ?? '';
      final rawDigits = m.group(2) ?? m.group(3) ?? '';
      if (sign.isEmpty || rawDigits.isEmpty) continue;
      if (_isLikelyPhoneDigits(rawDigits)) continue;
      final amount = int.tryParse(rawDigits.replaceAll(',', ''));
      if (amount == null || amount <= 0) continue;
      return _TransactionInfo(
        amountRial: amount,
        txType: sign == '-' ? TransactionType.debit : TransactionType.credit,
      );
    }

    return null;
  }

  int? _parseBalance(String text) {
    final match = _balanceRegex.firstMatch(text);
    if (match == null) return null;

    final rawAmount =
        (match.group(1) ?? '').replaceAll(RegExp(r'[,\./]+$'), '');
    final cleanedAmount = rawAmount.replaceAll(RegExp(r'[,\./]'), '');
    final amount = int.tryParse(cleanedAmount);
    if (amount == null || amount < 0) return null;

    final unit = (match.group(2) ?? '').toLowerCase();
    final isToman =
        unit.contains('تومان') || unit.contains('تومن') || unit.contains('toman');
    return isToman ? amount * 10 : amount;
  }

  String? _parseCardTail(String text) {
    final cardSafe = _stripUssdCodes(text);
    // Match full masked PANs first so "کارت 6037-****-****-4532" extracts 4532, not 6037.
    final maskedPanMatch = _maskedPanRegex.firstMatch(cardSafe);
    if (maskedPanMatch != null) return maskedPanMatch.group(1);

    final starMatch = _cardStarRegex.firstMatch(cardSafe);
    if (starMatch != null) return starMatch.group(1);

    final keywordMatch = _cardKeywordRegex.firstMatch(cardSafe);
    if (keywordMatch != null) {
      return keywordMatch.group(1) ?? keywordMatch.group(2);
    }
    return null;
  }
}

class _TransactionInfo {
  const _TransactionInfo({required this.amountRial, this.txType});
  final int amountRial;
  final TransactionType? txType;
}
