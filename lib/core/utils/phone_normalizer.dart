import 'text_normalizer.dart';

final RegExp _phoneNoiseRegex = RegExp(
  r'[\s\-\(\)\.\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
);

/// Normalizes Iranian and international phone numbers into standard format.
///
/// Example:
/// - `+989123456789` -> `09123456789`
/// - `00989123456789` -> `09123456789`
/// - `989123456789` -> `09123456789`
/// - `+9809123456789` -> `09123456789`
/// - `9123456789` -> `09123456789`
/// - `(0912) 345-6789` -> `09123456789`
String normalizePhone(String raw) {
  var s = normalizeDigits(raw).replaceAll(_phoneNoiseRegex, '');
  if (s.isEmpty) return '';

  if (s == '+98' || s == '0098') return '';

  if (s.startsWith('+98')) {
    final rest = s.substring(3);
    if (rest.startsWith('09') && rest.length == 11) {
      s = rest;
    } else if (rest.startsWith('9') && rest.length == 10) {
      s = '0$rest';
    } else if (rest.isNotEmpty) {
      s = rest;
    } else {
      return '';
    }
  } else if (s.startsWith('0098')) {
    final rest = s.substring(4);
    if (rest.startsWith('09') && rest.length == 11) {
      s = rest;
    } else if (rest.startsWith('9') && rest.length == 10) {
      s = '0$rest';
    } else if (rest.isNotEmpty) {
      s = rest;
    } else {
      return '';
    }
  } else if (s.startsWith('98') && s.length == 12 && s[2] == '9') {
    s = '0${s.substring(2)}';
  } else if (s.length == 10 && RegExp(r'^9\d{9}$').hasMatch(s)) {
    s = '0$s';
  }

  return s;
}

/// Identifies whether the sender address is a saved contact, personal number, or service code.
enum SenderType {
  contact,
  personal,
  service,
}

/// Detects the [SenderType] based on the sender's address and the saved contacts set.
SenderType detectSenderType(String address, Set<String> contactNumbers) {
  final normalized = normalizePhone(address);
  if (normalized.isEmpty || normalized == '0') {
    return SenderType.service;
  }
  if (contactNumbers.contains(normalized)) {
    return SenderType.contact;
  }
  // If it's a standard Iranian mobile number (09xxxxxxxxx) but not in contacts
  return RegExp(r'^09\d{9}$').hasMatch(normalized)
      ? SenderType.personal
      : SenderType.service;
}
