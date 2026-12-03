import 'digit_formatter.dart';

/// Extracts a likely 4-to-8 digit verification / OTP code from an SMS [body].
///
/// Normalizes Persian/Arabic digits to ASCII first so clipboard copy pastes an
/// immediately usable ASCII code, while skipping card-tail masks (`*1234`) and
/// monetary amounts. Returns `null` when no confident OTP token is detected.
String? extractOtpCode(String body) {
  final ascii = toEnglishDigits(body);

  // 1. High-confidence match immediately after an explicit code keyword.
  final explicitMatch = RegExp(
    r'(?:رمز\s*(?:یکبار\s*مصرف|پویا|دوم|عملیات)?|کد\s*(?:تایید|تائید|ورود|فعالسازی|فعال\s*سازی|احراز|بازیابی|عملیات)?|code|otp|passcode|pin)\s*[:=\-–—]?\s*([0-9]{4,8})(?!\d)',
    caseSensitive: false,
  ).firstMatch(ascii);
  if (explicitMatch != null) {
    return explicitMatch.group(1);
  }

  // 2. Standalone 4-to-7 digit token on a line or surrounded by whitespace,
  //    skipping masked card numbers (*1234) and currency amounts (12345 ریال).
  final sanitized = ascii
      .replaceAll(RegExp(r'\*{1,4}\d{4}'), ' ')
      .replaceAll(
        RegExp(r'\d[\d,]+\s*(?:ریال|ريال|تومان|تومن|IRR|TMN)'),
        ' ',
      );
  final standalone = RegExp(
    r'(?:^|[\s:\-=])([0-9]{4,7})(?=$|[\s\.,،;!؟])',
  ).firstMatch(sanitized);
  return standalone?.group(1);
}
