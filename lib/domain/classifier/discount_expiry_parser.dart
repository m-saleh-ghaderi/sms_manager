import 'package:flutter/foundation.dart';

import '../../core/utils/jalali_date.dart';
import '../../core/utils/text_normalizer.dart';

/// Parsed expiration status for a discount SMS message.
@immutable
class DiscountExpiryInfo {
  const DiscountExpiryInfo({
    this.expiresAt,
    this.jalaliExpiry,
  });

  static const DiscountExpiryInfo none = DiscountExpiryInfo();

  /// Local deadline timestamp when the discount expires, or `null` if unknown.
  final DateTime? expiresAt;

  /// Calendar expiry date in Jalali format when date-level precision applies.
  final JalaliDate? jalaliExpiry;

  bool get hasExpiry => expiresAt != null;

  bool isExpiredAt(DateTime now) => expiresAt != null && now.isAfter(expiresAt!);
}

/// Offline parser that extracts expiration deadlines from Iranian discount SMS text.
///
/// Supports three forms of expiry expressions:
/// 1. Numeric Jalali dates (e.g. `1405/09/15`, `05/09/15`, `تا 09/15`).
/// 2. Month-name Jalali dates (e.g. `۱۵ آذر`, `تا پایان آذر ۱۴۰۵`).
/// 3. Relative durations anchored to the message's received timestamp
///    (e.g. `تا ۲۴ ساعت`, `تا پایان امروز`, `۳ روز مهلت`, `تا یک هفته`).
class DiscountExpiryParser {
  const DiscountExpiryParser();

  static const String _persianOrAlnum =
      r'[\u0621-\u064A\u067E\u0686\u0698\u06AF\u06A9\u06CCa-zA-Z0-9]';

  static const String _cues =
      r'(?<!' +
      _persianOrAlnum +
      r')(?:تا|لغایت|اعتبار|معتبر(?:\s*تا)?|انقضا|مهلت|فرصت|فقط)';

  static const String _yearSuffix =
      r'(?:\s*(?:ماه\s*)?(1[34]\d{2}|\d{2})(?!\d|\s*(?:[%٪]|درصد|هزار|میلیون|تومان|تومن|ریال|ساعت|روز|شب|دقیقه)))?';

  static const Map<String, int> _monthNumbers = {
    'فروردین': 1,
    'اردیبهشت': 2,
    'خرداد': 3,
    'تیر': 4,
    'مرداد': 5,
    'شهریور': 6,
    'مهر': 7,
    'ابان': 8,
    'اذر': 9,
    'دی': 10,
    'بهمن': 11,
    'اسفند': 12,
  };

  static const Map<String, int> _numberWords = {
    'یک': 1,
    'دو': 2,
    'سه': 3,
    'چهار': 4,
    'پنج': 5,
    'شش': 6,
    'هفت': 7,
    'هشت': 8,
    'نه': 9,
    'ده': 10,
    'دوازده': 12,
    'بیست': 20,
  };

  static const String _monthsPattern =
      r'فروردین|اردیبهشت|خرداد|تیر|مرداد|شهریور|مهر|ابان|اذر|دی|بهمن|اسفند';

  static final RegExp _fullNumericDateRegex = RegExp(
    r'(?:(' +
        _cues +
        r')\s*(?:تاریخ\s*|روز\s*)?)?(?<!\d)(1[34]\d{2})[/\-\.](\d{1,2})[/\-\.](\d{1,2})(?!\d)',
  );

  static final RegExp _shortYearNumericDateRegex = RegExp(
    r'(?:(' +
        _cues +
        r')\s*(?:تاریخ\s*|روز\s*)?)?(?<!\d)(\d{2})[/\-](\d{1,2})[/\-](\d{1,2})(?!\d)',
  );

  static final RegExp _monthDayOnlyRegex = RegExp(
    _cues + r'\s*(?:تاریخ\s*|روز\s*)?(\d{1,2})[/\-](\d{1,2})(?!\s*[/\-]\d|\d)',
  );

  static final RegExp _monthNameDateRegex = RegExp(
    r'(?:(' +
        _cues +
        r')\s*(?:تاریخ\s*|روز\s*)?)?(?<!\d)(\d{1,2})\s+(' +
        _monthsPattern +
        r')(?!' +
        _persianOrAlnum +
        r')' +
        _yearSuffix,
  );

  static final RegExp _endOfMonthNameRegex = RegExp(
    _cues +
        r'\s*(?:پایان|اخر)\s*(?:ماه\s*)?(' +
        _monthsPattern +
        r')(?!' +
        _persianOrAlnum +
        r')' +
        _yearSuffix,
  );

  static final RegExp _durationPrefixRegex = RegExp(
    r'(?:(?<!' +
        _persianOrAlnum +
        r')(?:تا|فقط|تنها|به\s*مدت|بمدت|مهلت|اعتبار|انقضا|فرصت|معتبر(?:\s*تا)?))\s*(\d{1,3}|' +
        _wordNumberPattern +
        r')\s*(ساعت|ساعته|روز|روزه|هفته|ماه)(?!\s*کاری)(?:\s*(?:اینده|بعد|دیگر|دیگه|باقی\s*مانده|باقی\s*مونده|مانده|مونده|فرصت|اعتبار|مهلت))?',
  );

  static final RegExp _durationSuffixRegex = RegExp(
    r'(?<![\d\u0600-\u06FF])(\d{1,3}|' +
        _wordNumberPattern +
        r')\s*(ساعت|ساعته|روز|روزه|هفته|ماه)\s*(?:مهلت|اعتبار|فرصت|اینده|دیگر|دیگه|باقی\s*مانده|باقی\s*مونده|مانده|مونده)',
  );

  static final RegExp _todayRegex = RegExp(
    r'(?:تا\s*(?:(?:پایان|اخر|ساعت\s*24)\s*)?(?:امروز|امشب)|فقط\s*(?:امروز|امشب)|امشب\s*فرصت)',
  );

  static final RegExp _tomorrowRegex = RegExp(
    r'(?:تا\s*(?:(?:پایان|اخر)\s*)?فردا(?:\s*شب)?|فقط\s*فردا)',
  );

  static final RegExp _dayAfterTomorrowRegex = RegExp(
    r'(?:تا\s*(?:(?:پایان|اخر)\s*)?پس\s*فردا)',
  );

  static final RegExp _endOfWeekRegex = RegExp(
    r'(?:تا\s*(?:پایان|اخر)\s*هفته|فقط\s*این\s*هفته)',
  );

  static final RegExp _endOfCurrentMonthRegex = RegExp(
    r'(?:تا\s*(?:پایان|اخر)\s*ماه|فقط\s*این\s*ماه)',
  );

  static final String _wordNumberPattern = _numberWords.keys.join('|');

  /// Evaluates [body] with [receivedAt] as anchor for relative deadlines.
  DiscountExpiryInfo parse({
    required String body,
    required DateTime receivedAt,
  }) {
    final text = normalizeText(body);
    if (text.isEmpty) return DiscountExpiryInfo.none;

    final receivedJalali = JalaliDate.fromDateTime(receivedAt);

    final numericJalali = _parseNumericJalali(text, receivedJalali);
    if (numericJalali != null) {
      return DiscountExpiryInfo(
        expiresAt: _endOfDay(numericJalali.toDateTime()),
        jalaliExpiry: numericJalali,
      );
    }

    final namedJalali = _parseNamedJalali(text, receivedJalali);
    if (namedJalali != null) {
      return DiscountExpiryInfo(
        expiresAt: _endOfDay(namedJalali.toDateTime()),
        jalaliExpiry: namedJalali,
      );
    }

    return _parseRelativeExpiry(text, receivedAt, receivedJalali) ??
        DiscountExpiryInfo.none;
  }

  JalaliDate? _parseNumericJalali(String text, JalaliDate receivedJalali) {
    final fullDate = _pickBestJalaliCandidate(
      _fullNumericDateRegex.allMatches(text),
      (m) {
        final year = int.tryParse(m.group(2)!);
        final month = int.tryParse(m.group(3)!);
        final day = int.tryParse(m.group(4)!);
        final date = _buildValidJalali(year, month, day);
        if (date == null) return null;
        return _JalaliCandidate(date: date, hasCue: m.group(1) != null);
      },
    );
    if (fullDate != null) return fullDate;

    final shortYearDate = _pickBestJalaliCandidate(
      _shortYearNumericDateRegex.allMatches(text),
      (m) {
        final hasCue = m.group(1) != null;
        final yy = int.tryParse(m.group(2)!);
        final month = int.tryParse(m.group(3)!);
        final day = int.tryParse(m.group(4)!);
        if (yy == null) return null;
        // Require either a cue word or plausible 2-digit Jalali year (e.g. 03..15).
        if (!hasCue && yy > 20 && yy < 95) return null;
        final year = _expandTwoDigitYear(yy);
        final date = _buildValidJalali(year, month, day);
        if (date == null) return null;
        return _JalaliCandidate(date: date, hasCue: hasCue);
      },
    );
    if (shortYearDate != null) return shortYearDate;

    final monthDay = _pickBestJalaliCandidate(
      _monthDayOnlyRegex.allMatches(text),
      (m) {
        final month = int.tryParse(m.group(1)!);
        final day = int.tryParse(m.group(2)!);
        if (month == null || day == null) return null;
        final year = _inferJalaliYear(month, receivedJalali);
        final date = _buildValidJalali(year, month, day);
        if (date == null) return null;
        return _JalaliCandidate(date: date, hasCue: true);
      },
    );
    return monthDay;
  }

  JalaliDate? _parseNamedJalali(String text, JalaliDate receivedJalali) {
    final endOfMonth = _pickBestJalaliCandidate(
      _endOfMonthNameRegex.allMatches(text),
      (m) {
        final month = _monthNumbers[m.group(1)!];
        if (month == null) return null;
        final rawYear = m.group(2);
        final year = rawYear != null
            ? _parseExplicitOrShortYear(rawYear)
            : _inferJalaliYear(month, receivedJalali);
        if (year == null) return null;
        final day = JalaliDate.daysInMonth(year, month);
        final date = _buildValidJalali(year, month, day);
        if (date == null) return null;
        return _JalaliCandidate(date: date, hasCue: true);
      },
    );
    if (endOfMonth != null) return endOfMonth;

    return _pickBestJalaliCandidate(
      _monthNameDateRegex.allMatches(text),
      (m) {
        final day = int.tryParse(m.group(2)!);
        final month = _monthNumbers[m.group(3)!];
        if (day == null || month == null) return null;
        final rawYear = m.group(4);
        final year = rawYear != null
            ? _parseExplicitOrShortYear(rawYear)
            : _inferJalaliYear(month, receivedJalali);
        if (year == null) return null;
        final date = _buildValidJalali(year, month, day);
        if (date == null) return null;
        return _JalaliCandidate(date: date, hasCue: m.group(1) != null);
      },
    );
  }

  DiscountExpiryInfo? _parseRelativeExpiry(
    String text,
    DateTime receivedAt,
    JalaliDate receivedJalali,
  ) {
    final durationMatch =
        _durationPrefixRegex.firstMatch(text) ?? _durationSuffixRegex.firstMatch(text);
    if (durationMatch != null) {
      final count = _parseCount(durationMatch.group(1)!);
      final unit = durationMatch.group(2)!;
      if (count != null && count > 0) {
        if (unit.startsWith('ساعت')) {
          final deadline = receivedAt.add(Duration(hours: count));
          return DiscountExpiryInfo(
            expiresAt: deadline,
            jalaliExpiry: JalaliDate.fromDateTime(deadline),
          );
        }
        if (unit.startsWith('روز')) {
          final deadline = _endOfDay(receivedAt.add(Duration(days: count)));
          return DiscountExpiryInfo(
            expiresAt: deadline,
            jalaliExpiry: JalaliDate.fromDateTime(deadline),
          );
        }
        if (unit == 'هفته') {
          final deadline =
              _endOfDay(receivedAt.add(Duration(days: count * 7)));
          return DiscountExpiryInfo(
            expiresAt: deadline,
            jalaliExpiry: JalaliDate.fromDateTime(deadline),
          );
        }
        if (unit == 'ماه') {
          final targetJalali = receivedJalali.addMonths(count);
          return DiscountExpiryInfo(
            expiresAt: _endOfDay(targetJalali.toDateTime()),
            jalaliExpiry: targetJalali,
          );
        }
      }
    }

    if (_dayAfterTomorrowRegex.hasMatch(text)) {
      final deadline = _endOfDay(receivedAt.add(const Duration(days: 2)));
      return DiscountExpiryInfo(
        expiresAt: deadline,
        jalaliExpiry: JalaliDate.fromDateTime(deadline),
      );
    }

    if (_tomorrowRegex.hasMatch(text)) {
      final deadline = _endOfDay(receivedAt.add(const Duration(days: 1)));
      return DiscountExpiryInfo(
        expiresAt: deadline,
        jalaliExpiry: JalaliDate.fromDateTime(deadline),
      );
    }

    if (_todayRegex.hasMatch(text)) {
      final deadline = _endOfDay(receivedAt);
      return DiscountExpiryInfo(
        expiresAt: deadline,
        jalaliExpiry: receivedJalali,
      );
    }

    if (_endOfWeekRegex.hasMatch(text)) {
      final daysUntilFriday = 6 - receivedJalali.persianWeekday;
      final deadline =
          _endOfDay(receivedAt.add(Duration(days: daysUntilFriday)));
      return DiscountExpiryInfo(
        expiresAt: deadline,
        jalaliExpiry: JalaliDate.fromDateTime(deadline),
      );
    }

    if (_endOfCurrentMonthRegex.hasMatch(text)) {
      final endOfMonth = receivedJalali.endOfMonth;
      return DiscountExpiryInfo(
        expiresAt: _endOfDay(endOfMonth.toDateTime()),
        jalaliExpiry: endOfMonth,
      );
    }

    return null;
  }

  JalaliDate? _pickBestJalaliCandidate(
    Iterable<RegExpMatch> matches,
    _JalaliCandidate? Function(RegExpMatch match) builder,
  ) {
    final candidates = <_JalaliCandidate>[];
    for (final match in matches) {
      final candidate = builder(match);
      if (candidate != null) {
        candidates.add(candidate);
      }
    }
    if (candidates.isEmpty) return null;

    // Prefer candidates explicitly preceded by an expiry cue (e.g. "از X تا Y" -> Y).
    final cued = candidates.where((c) => c.hasCue).toList();
    final pool = cued.isNotEmpty ? cued : candidates;
    pool.sort((a, b) => a.date.compareTo(b.date));
    return pool.last.date;
  }

  static int? _parseExplicitOrShortYear(String raw) {
    final parsed = int.tryParse(raw);
    if (parsed == null) return null;
    if (raw.length == 2) return _expandTwoDigitYear(parsed);
    return parsed;
  }

  static int _expandTwoDigitYear(int yy) => yy >= 90 ? 1300 + yy : 1400 + yy;

  static int _inferJalaliYear(int targetMonth, JalaliDate receivedJalali) {
    // Only roll forward across the Nowruz boundary (Bahman/Esfand -> Farvardin/Ordibehesht)
    // so expired Spring offers received in autumn are never resurrected by a full year.
    if (receivedJalali.month >= 11 && targetMonth <= 2) {
      return receivedJalali.year + 1;
    }
    return receivedJalali.year;
  }

  static JalaliDate? _buildValidJalali(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 1380 || year > 1499) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > JalaliDate.daysInMonth(year, month)) return null;
    return JalaliDate(year, month, day);
  }

  static int? _parseCount(String token) {
    return int.tryParse(token) ?? _numberWords[token];
  }

  static DateTime _endOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day, 23, 59, 59);
  }
}

class _JalaliCandidate {
  const _JalaliCandidate({
    required this.date,
    required this.hasCue,
  });

  final JalaliDate date;
  final bool hasCue;
}
