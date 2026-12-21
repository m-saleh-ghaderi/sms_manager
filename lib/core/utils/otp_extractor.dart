import 'text_normalizer.dart';

/// Extracts a likely 4-to-8 digit verification / OTP code from an SMS [body].
///
/// Normalizes Persian/Arabic digits, Arabic letter variants, ZWNJ, and bidi marks
/// first so clipboard copy pastes an immediately usable ASCII code, while
/// skipping card-tail masks (`*1234`, `6037-****-****-4532`) and monetary amounts.
/// Returns `null` when no confident OTP token is detected.
String? extractOtpCode(String body) {
  final normalized = normalizeText(body, zwnjAsSpace: true);

  // 1. High-confidence match immediately after an explicit code keyword.
  final explicitMatch = RegExp(
    r'(?:رمز\s*(?:یک\s*بار\s*مصرف|دوم\s*پویا|پویا|دوم|عملیات)?|کد\s*(?:تایید|ورود|فعال\s*سازی|احراز|بازیابی|عملیات)?|\b(?:otp|passcode|pin|code)\b)(?:\s+(?:شما|موقت|جدید|is|است))?\s*[:=\-–—]?\s*([0-9]{4,8})(?!\d)',
    caseSensitive: false,
  ).firstMatch(normalized);
  if (explicitMatch != null) {
    return explicitMatch.group(1);
  }

  // 2. Standalone 4-to-7 digit token on a line or surrounded by whitespace,
  //    skipping masked PANs (6037-****-****-4532 / *1234) and currency amounts.
  final sanitized = normalized
      .replaceAll(
        RegExp(r'\b\d{4}[-\s*]+(?:\*{4}|x{4})(?:[-\s*]+(?:\*{4}|x{4}))?[-\s*]+\d{4}\b'),
        ' ',
      )
      .replaceAll(RegExp(r'\*{1,4}\d{4}'), ' ')
      .replaceAll(
        RegExp(
          r'\d[\d,\.]*\s*(?:ریال|ریالی|تومان|تومانی|تومن|تومنی|irr|tmn)',
          caseSensitive: false,
        ),
        ' ',
      );
  final standaloneRegex = RegExp(
    r'(?:^|[\s:\-=])([0-9]{4,7})(?=$|[\s\.,،;!؟])',
  );
  final noisePrefixRegex = RegExp(
    r'(?:shipping|barcode|tracking|order|invoice|ref(?:erence)?|postal|zip|مرسوله|پیگیری|فاکتور|سفارش|بارکد|کد\s*پستی|شماره\s*(?:پیگیری|سفارش|مرسوله|فاکتور|بسته))\s*[:=\-–—#]?\s*$',
    caseSensitive: false,
  );
  for (final match in standaloneRegex.allMatches(sanitized)) {
    final prefix = sanitized.substring(0, match.start).trimRight();
    if (noisePrefixRegex.hasMatch(prefix)) {
      continue;
    }
    return match.group(1);
  }
  return null;
}
