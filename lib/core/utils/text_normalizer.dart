/// Utilities for normalizing Persian/Arabic SMS text before classification.
///
/// Handles Arabic ↔ Persian character unification, digit conversion,
/// ZWNJ removal, and whitespace collapsing — critical for reliable
/// keyword matching in Iranian SMS messages.
library;

/// Converts Arabic/Persian digits (۰-۹ and ٠-٩) to ASCII 0-9.
String normalizeDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x06F0 && rune <= 0x06F9) {
      // Persian digits ۰-۹
      buffer.writeCharCode(0x30 + (rune - 0x06F0));
    } else if (rune >= 0x0660 && rune <= 0x0669) {
      // Arabic-Indic digits ٠-٩
      buffer.writeCharCode(0x30 + (rune - 0x0660));
    } else if (rune == 0x066C) {
      // Arabic thousands separator ٬ → ASCII comma
      buffer.write(',');
    } else if (rune == 0x066B) {
      // Arabic decimal separator ٫ → ASCII dot
      buffer.write('.');
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

final RegExp _diacriticsAndTatweelRegex = RegExp(r'[\u0640\u064B-\u065F\u0670]');
final RegExp _invisibleBidiRegex =
    RegExp(r'[\u200B\u200E\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');

/// Normalizes Arabic letters (ي/ى/ئ/ك/ؤ/ة/ۀ/آ/أ/إ/ٱ) and removes tatweel/diacritics.
String unifyArabicPersian(String input) {
  return input
      .replaceAll('ي', 'ی')
      .replaceAll('ى', 'ی')
      .replaceAll('ئ', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('ة', 'ه')
      .replaceAll('ۀ', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll(_diacriticsAndTatweelRegex, '');
}

/// Full text normalization pipeline for SMS classification.
///
/// 1. Persian/Arabic digit → ASCII digit
/// 2. Arabic letter unification (ي/ى/ئ→ی, ك→ک, ؤ→و, etc.)
/// 3. Strip invisible bidi/zero-width marks (never turned into spaces)
/// 4. ZWNJ (‌) handling ([zwnjAsSpace] converts to `' '` for multi-word
///    phrases like `کارت‌به‌کارت`, while default strips ZWNJ so joined tokens
///    like `پی‌گیری` match `پیگیری`)
/// 5. Lowercase for Latin characters and whitespace collapsing
String normalizeText(String raw, {bool zwnjAsSpace = false}) {
  var text = normalizeDigits(raw);
  text = unifyArabicPersian(text);
  // Strip invisible bidi/zero-width marks so numbers like `500\u200E,000` stay intact.
  text = text.replaceAll(_invisibleBidiRegex, '');
  // Handle Zero-Width Non-Joiner (U+200C)
  text = text.replaceAll('\u200C', zwnjAsSpace ? ' ' : '');
  text = text.toLowerCase();
  // Collapse multiple whitespace
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text;
}

/// Strips all non-digit characters and returns the numeric string.
String extractDigitsOnly(String input) {
  return normalizeDigits(input).replaceAll(RegExp(r'[^0-9]'), '');
}
