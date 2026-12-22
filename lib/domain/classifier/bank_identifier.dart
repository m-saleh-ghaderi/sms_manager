import '../../core/utils/text_normalizer.dart';

/// Canonical metadata describing an Iranian bank or neobank.
class _BankSpec {
  const _BankSpec({
    required this.canonicalName,
    this.bodyPhrases = const [],
    this.senderTokens = const [],
    this.senderWordTokens = const [],
  });

  final String canonicalName;
  final List<String> bodyPhrases;
  final List<String> senderTokens;
  final List<String> senderWordTokens;
}

/// Canonical label for bank SMS whose issuing bank could not be identified.
const String kOtherBanksLabel = 'سایر بانک‌ها';

/// Identifies the canonical Persian bank name from an SMS sender address
/// and/or normalized message body (including Shetab 6/8-digit card BIN prefixes).
abstract final class BankIdentifier {
  /// Longest-prefix-first Shetab BIN mapping (8-digit BluBank must precede 6-digit Saman).
  static const List<(String prefix, String bankName)> _binPrefixes = [
    ('62198619', 'بلوبانک'),
    ('621986', 'بانک سامان'),
    ('603799', 'بانک ملی'),
    ('610433', 'بانک ملت'),
    ('991975', 'بانک ملت'),
    ('603769', 'بانک صادرات'),
    ('627353', 'بانک تجارت'),
    ('585983', 'بانک تجارت'),
    ('589210', 'بانک سپه'),
    ('627381', 'بانک انصار'),
    ('636949', 'بانک حکمت'),
    ('606373', 'بانک مهر ایران'),
    ('502229', 'بانک پاسارگاد'),
    ('639347', 'بانک پاسارگاد'),
    ('628023', 'بانک مسکن'),
    ('603770', 'بانک کشاورزی'),
    ('639217', 'بانک کشاورزی'),
    ('589463', 'بانک رفاه'),
    ('622106', 'بانک پارسیان'),
    ('639194', 'بانک پارسیان'),
    ('627884', 'بانک پارسیان'),
    ('627412', 'بانک اقتصاد نوین'),
    ('502806', 'بانک شهر'),
    ('504706', 'بانک شهر'),
    ('636214', 'بانک آینده'),
    ('502938', 'بانک دی'),
    ('639607', 'بانک سرمایه'),
    ('504172', 'بانک رسالت'),
    ('627488', 'بانک کارآفرین'),
    ('502910', 'بانک کارآفرین'),
    ('639346', 'بانک سینا'),
    ('505416', 'بانک گردشگری'),
    ('505785', 'بانک ایران زمین'),
    ('627760', 'پست بانک'),
    ('502908', 'بانک توسعه تعاون'),
    ('585947', 'بانک خاورمیانه'),
    ('627961', 'بانک صنعت و معدن'),
  ];

  /// Extracts masked or full PAN prefixes from text while avoiding arbitrary tracking IDs.
  static final RegExp _panCandidateRegex = RegExp(
    r'\b(\d{4}[-\s]\d{2}[*\dxX]{2}[-\s*]*[*\dxX]{4}[-\s*]*\d{4}|\d{6,8}[-\s*]*[*xX]{2,8}[-\s*]*\d{4}|\d{16})\b',
    caseSensitive: false,
  );

  static const List<_BankSpec> _specs = [
    _BankSpec(
      canonicalName: 'بلوبانک',
      bodyPhrases: ['بلوبانک', 'بلو بانک', 'بلوجونیور', 'بلو جونیور'],
      senderTokens: ['blubank', 'blu-bank'],
      senderWordTokens: ['blu'],
    ),
    _BankSpec(
      canonicalName: 'ویپاد',
      bodyPhrases: ['ویپاد', 'وی پاد'],
      senderTokens: ['wepod'],
    ),
    _BankSpec(
      canonicalName: 'بانکینو',
      bodyPhrases: ['بانکینو'],
      senderTokens: ['bankino'],
    ),
    _BankSpec(
      canonicalName: 'بانک ملت',
      bodyPhrases: ['بانک ملت', 'بهپرداخت ملت', 'همراه بانک ملت', 'حساب ملت', 'موبایل بانک ملت'],
      senderTokens: ['mellat', 'bankmellat', 'mellatbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک ملی',
      bodyPhrases: ['بانک ملی', 'همراه بانک ملی', 'حساب ملی', 'کارت ملی', 'موبایل بانک ملی'],
      senderTokens: ['mellibank', 'bankmelli'],
      senderWordTokens: ['bmi', 'melli'],
    ),
    _BankSpec(
      canonicalName: 'بانک صادرات',
      bodyPhrases: ['بانک صادرات', 'همراه بانک صادرات', 'حساب صادرات'],
      senderTokens: ['saderat', 'banksaderat'],
      senderWordTokens: ['bsi'],
    ),
    _BankSpec(
      canonicalName: 'بانک سامان',
      bodyPhrases: ['بانک سامان', 'سامان بانک', 'همراه بانک سامان', 'حساب سامان'],
      senderTokens: ['saman', 'banksaman', 'sb24'],
    ),
    _BankSpec(
      canonicalName: 'بانک پاسارگاد',
      bodyPhrases: ['بانک پاسارگاد', 'همراه بانک پاسارگاد', 'حساب پاسارگاد'],
      senderTokens: ['pasargad', 'bankpasargad'],
      senderWordTokens: ['bpi'],
    ),
    _BankSpec(
      canonicalName: 'بانک تجارت',
      bodyPhrases: ['بانک تجارت', 'همراه بانک تجارت', 'حساب تجارت'],
      senderTokens: ['tejarat', 'banktejarat'],
    ),
    _BankSpec(
      canonicalName: 'بانک سپه',
      bodyPhrases: ['بانک سپه', 'همراه بانک سپه', 'حساب سپه'],
      senderTokens: ['sepah', 'banksepah'],
    ),
    _BankSpec(
      canonicalName: 'بانک مسکن',
      bodyPhrases: ['بانک مسکن', 'همراه بانک مسکن', 'حساب مسکن'],
      senderTokens: ['maskan', 'bankmaskan'],
    ),
    _BankSpec(
      canonicalName: 'بانک کشاورزی',
      bodyPhrases: [
        'بانک کشاورزی',
        'همراه بانک کشاورزی',
        'حساب کشاورزی',
        'bki.ir',
        'bki. ir',
      ],
      senderTokens: ['keshavarzi', 'bki'],
    ),
    _BankSpec(
      canonicalName: 'بانک رفاه',
      bodyPhrases: ['بانک رفاه', 'همراه بانک رفاه', 'حساب رفاه'],
      senderTokens: ['refah', 'bankrefah'],
    ),
    _BankSpec(
      canonicalName: 'بانک پارسیان',
      bodyPhrases: ['بانک پارسیان', 'همراه بانک پارسیان', 'حساب پارسیان'],
      senderTokens: ['parsian'],
      senderWordTokens: ['pec'],
    ),
    _BankSpec(
      canonicalName: 'بانک اقتصاد نوین',
      bodyPhrases: ['اقتصاد نوین', 'بانک اقتصاد'],
      senderTokens: ['eghtesad', 'enbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک شهر',
      bodyPhrases: ['بانک شهر', 'همراه بانک شهر', 'حساب شهر'],
      senderTokens: ['shahrbank', 'bankshahr'],
      senderWordTokens: ['shahr'],
    ),
    _BankSpec(
      canonicalName: 'بانک آینده',
      bodyPhrases: ['بانک اینده', 'همراه بانک اینده'],
      senderTokens: ['ayandeh', 'ba24'],
    ),
    _BankSpec(
      canonicalName: 'بانک دی',
      bodyPhrases: ['بانک دی', 'همراه بانک دی'],
      senderTokens: ['daybank', 'bankdey'],
      senderWordTokens: ['dey'],
    ),
    _BankSpec(
      canonicalName: 'بانک سرمایه',
      bodyPhrases: ['بانک سرمایه'],
      senderTokens: ['sarmayeh', 'sarmaye'],
    ),
    _BankSpec(
      canonicalName: 'بانک رسالت',
      bodyPhrases: ['بانک رسالت', 'قرض الحسنه رسالت'],
      senderTokens: ['resalat', 'rqbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک مهر ایران',
      bodyPhrases: ['بانک مهر ایران', 'قرض الحسنه مهر', 'بانک مهر'],
      senderTokens: ['mehriran', 'qmb'],
      senderWordTokens: ['mehr'],
    ),
    _BankSpec(
      canonicalName: 'بانک کارآفرین',
      bodyPhrases: ['بانک کارافرین'],
      senderTokens: ['karafarin'],
    ),
    _BankSpec(
      canonicalName: 'بانک سینا',
      bodyPhrases: ['بانک سینا'],
      senderTokens: ['sinabank', 'banksina'],
      senderWordTokens: ['sina'],
    ),
    _BankSpec(
      canonicalName: 'بانک گردشگری',
      bodyPhrases: ['بانک گردشگری'],
      senderTokens: ['gardeshgari', 'tourismbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک ایران زمین',
      bodyPhrases: ['بانک ایران زمین', 'ایران زمین'],
      senderTokens: ['iranzamin', 'iran zamin', 'izbank'],
    ),
    _BankSpec(
      canonicalName: 'پست بانک',
      bodyPhrases: ['پست بانک'],
      senderTokens: ['postbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک توسعه تعاون',
      bodyPhrases: ['توسعه تعاون'],
      senderTokens: ['ttbank'],
    ),
    _BankSpec(
      canonicalName: 'بانک خاورمیانه',
      bodyPhrases: ['بانک خاورمیانه'],
      senderTokens: ['middleeastbank', 'mebank'],
    ),
    _BankSpec(
      canonicalName: 'بانک صنعت و معدن',
      bodyPhrases: ['بانک صنعت'],
      senderWordTokens: ['sanat', 'bim'],
    ),
    _BankSpec(
      canonicalName: 'بانک انصار',
      bodyPhrases: ['بانک انصار'],
      senderWordTokens: ['ansar'],
    ),
    _BankSpec(
      canonicalName: 'بانک حکمت',
      bodyPhrases: ['بانک حکمت'],
      senderWordTokens: ['hekmat'],
    ),
  ];

  /// Checks whether [word] matches on token boundaries in normalized [text].
  static bool containsWord(String text, String word) {
    final pattern = RegExp(
      '(?<![\\u0621-\\u064A\\u067E\\u0686\\u0698\\u06AF\\u06A9\\u06CCa-z0-9])${RegExp.escape(word)}(?![\\u0621-\\u064A\\u067E\\u0686\\u0698\\u06AF\\u06A9\\u06CCa-z0-9])',
    );
    return pattern.hasMatch(text);
  }

  /// Matches an Iranian bank from a masked or full Shetab card BIN inside [text].
  static String? matchByCardBin(String text) {
    for (final match in _panCandidateRegex.allMatches(text)) {
      final leadingDigits = match
          .group(1)!
          .replaceAll(RegExp(r'[-\s]'), '')
          .split(RegExp(r'[*xX]'))
          .first;
      if (leadingDigits.length < 6) continue;
      for (final (prefix, bankName) in _binPrefixes) {
        if (leadingDigits.startsWith(prefix)) {
          return bankName;
        }
      }
    }
    return null;
  }

  /// Returns the matched canonical Iranian bank name, or `null` if no known
  /// bank signature appears in [normalizedText] or [normalizedAddress].
  static String? matchKnownBank({
    required String normalizedText,
    required String normalizedAddress,
    String? spacedText,
  }) {
    // 1. Check bank names mentioned in the SMS body (handles numeric short codes like 30001414).
    for (final spec in _specs) {
      for (final phrase in spec.bodyPhrases) {
        if (normalizedText.contains(phrase) ||
            (spacedText != null && spacedText.contains(phrase))) {
          return spec.canonicalName;
        }
      }
    }

    // 2. Check Shetab card BIN (8-digit BluBank checked before 6-digit Saman).
    final binBank = matchByCardBin(spacedText ?? normalizedText);
    if (binBank != null) {
      return binBank;
    }

    // 3. Check distinctive bank sender identifiers.
    for (final spec in _specs) {
      for (final token in spec.senderTokens) {
        if (normalizedAddress.contains(token)) {
          return spec.canonicalName;
        }
      }
      for (final word in spec.senderWordTokens) {
        if (containsWord(normalizedAddress, word) ||
            normalizedAddress.contains('bank$word') ||
            normalizedAddress.contains('${word}bank')) {
          return spec.canonicalName;
        }
      }
    }

    return null;
  }

  /// Resolves a canonical bank label for an SMS already classified as `'bank'`.
  ///
  /// Never returns raw numeric short codes or SMS panel prefixes as bank names;
  /// unrecognized bank senders collapse to [kOtherBanksLabel] (`'سایر بانک‌ها'`).
  static String resolveBankName({
    required String rawBody,
    required String rawAddress,
  }) {
    final normalizedText = normalizeText(rawBody);
    final spacedText = normalizeText(rawBody, zwnjAsSpace: true);
    final normalizedAddress = normalizeText(rawAddress);

    final known = matchKnownBank(
      normalizedText: normalizedText,
      spacedText: spacedText,
      normalizedAddress: normalizedAddress,
    );
    return known ?? kOtherBanksLabel;
  }
}
