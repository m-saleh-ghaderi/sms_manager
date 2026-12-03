import 'text_normalizer.dart';

/// Utilities for formatting UI digits according to the active language.
///
/// Used only on UI-formatted values (numbers, dates, times, balances, badges),
/// intentionally leaving raw SMS bodies intact so Latin promo codes and URLs
/// are never altered.
String toPersianDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x30 && rune <= 0x39) {
      // ASCII 0-9 -> Persian ۰-۹
      buffer.writeCharCode(0x06F0 + (rune - 0x30));
    } else if (rune >= 0x0660 && rune <= 0x0669) {
      // Arabic-Indic ٠-٩ -> Persian ۰-۹
      buffer.writeCharCode(0x06F0 + (rune - 0x0660));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Converts any Persian or Arabic numerals back to ASCII `0-9`.
String toEnglishDigits(String input) => normalizeDigits(input);

/// Returns [input] with Persian digits when [isPersian] is true, or ASCII digits
/// otherwise.
String localizeDigits(String input, {required bool isPersian}) {
  return isPersian ? toPersianDigits(input) : toEnglishDigits(input);
}
