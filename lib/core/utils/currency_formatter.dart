import 'package:intl/intl.dart';

import 'digit_formatter.dart';

/// Display unit for Iranian bank amounts (stored internally as Rials).
enum CurrencyUnit {
  toman,
  rial,
}

/// Formats Iranian financial amounts stored in Rials into Toman or Rial strings.
abstract final class CurrencyFormatter {
  static final NumberFormat _decimalFormat = NumberFormat('#,##0', 'en_US');

  /// Converts [amountRial] to the requested [unit].
  static int convertFromRial(int amountRial, CurrencyUnit unit) {
    return unit == CurrencyUnit.toman ? amountRial ~/ 10 : amountRial;
  }

  /// Localized unit label (`تومان` / `ریال` in Persian, `Toman` / `Rial` in English).
  static String unitLabel(CurrencyUnit unit, {bool isPersian = true}) {
    if (!isPersian) {
      return unit == CurrencyUnit.toman ? 'Toman' : 'Rial';
    }
    return unit == CurrencyUnit.toman ? 'تومان' : 'ریال';
  }

  /// Formats [amountRial] with thousand separators, optional localized unit suffix,
  /// and localized digits (Persian `۰-۹` when [isPersian] is true).
  static String format(
    int amountRial,
    CurrencyUnit unit, {
    bool includeUnit = true,
    bool isPersian = true,
  }) {
    final value = convertFromRial(amountRial.abs(), unit);
    final rawNumber = _decimalFormat.format(value);
    final formatted = localizeDigits(rawNumber, isPersian: isPersian);
    // Avoid emitting "-0 تومان" for -9..-1 Rial after integer truncation.
    final sign = (amountRial < 0 && value > 0) ? '-' : '';
    if (!includeUnit) return '$sign$formatted';
    return '$sign$formatted ${unitLabel(unit, isPersian: isPersian)}';
  }

  /// Compact axis/chart label (e.g. `۲.۵ م` / `2.5M` or `۴۵۰ ه` / `450K`).
  static String formatCompact(
    int amountRial,
    CurrencyUnit unit, {
    bool isPersian = true,
  }) {
    final value = convertFromRial(amountRial.abs(), unit);
    final sign = (amountRial < 0 && value > 0) ? '-' : '';
    final String raw;
    if (value == 0) {
      raw = '0';
    } else if (value >= 1000000000) {
      final b = (value / 1000000000)
          .toStringAsFixed(1)
          .replaceAll(RegExp(r'\.0$'), '');
      raw = isPersian ? '$b م.د' : '${b}B';
    } else if (value >= 1000000) {
      final millions = value / 1000000;
      final rounded = millions >= 10 ? millions.roundToDouble() : double.parse(millions.toStringAsFixed(1));
      if (rounded >= 1000) {
        final b = (rounded / 1000).toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
        raw = isPersian ? '$b م.د' : '${b}B';
      } else {
        final text = (millions >= 10
                ? millions.toStringAsFixed(0)
                : millions.toStringAsFixed(1))
            .replaceAll(RegExp(r'\.0$'), '');
        raw = isPersian ? '$text م' : '${text}M';
      }
    } else if (value >= 1000) {
      final k = (value / 1000).round();
      if (k >= 1000) {
        raw = isPersian ? '1 م' : '1M';
      } else {
        raw = isPersian ? '$k ه' : '${k}K';
      }
    } else {
      raw = '$value';
    }
    return localizeDigits('$sign$raw', isPersian: isPersian);
  }
}
