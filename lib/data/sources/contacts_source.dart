import 'package:flutter_contacts/flutter_contacts.dart';

import '../../core/utils/phone_normalizer.dart';

/// Data source responsible for fetching saved phone contacts and normalizing them.
///
/// Follows Single Responsibility Principle (SRP):
/// Isolates contacts fetching logic from classification and presentation.
class ContactsSource {
  const ContactsSource();

  /// Retrieves all phone numbers from the device contacts in normalized format.
  ///
  /// Throws if reading contacts fails so callers (e.g. reclassification and sync)
  /// can avoid misclassifying existing contacts as unknown or dropping sent threads.
  Future<Set<String>> getNormalizedNumbers() async {
    final contacts = await FlutterContacts.getAll(
      properties: {ContactProperty.phone},
    );

    final normalizedSet = <String>{};
    for (final contact in contacts) {
      for (final phone in contact.phones) {
        final normalized = normalizePhone(phone.number);
        if (normalized.isNotEmpty) {
          normalizedSet.add(normalized);
        }
      }
    }
    return normalizedSet;
  }

  /// Retrieves a map of normalized phone numbers to contact display names.
  Future<Map<String, String>> getContactNamesByPhone() async {
    try {
      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.name, ContactProperty.phone},
      );

      final namesByPhone = <String, String>{};
      for (final contact in contacts) {
        final displayName = contact.displayName?.trim() ?? '';
        if (displayName.isEmpty) continue;
        for (final phone in contact.phones) {
          final normalized = normalizePhone(phone.number);
          if (normalized.isNotEmpty) {
            namesByPhone.putIfAbsent(normalized, () => displayName);
          }
        }
      }
      return namesByPhone;
    } catch (_) {
      return const <String, String>{};
    }
  }
}
