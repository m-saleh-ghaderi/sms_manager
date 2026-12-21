import 'package:flutter/foundation.dart';

import '../../core/utils/phone_normalizer.dart';
import '../../core/utils/text_normalizer.dart';

/// Condition mode determining how a [CustomRule] matches an incoming SMS.
enum CustomRuleMatchMode {
  senderOnly,
  keywordOnly,
  senderAndKeyword,
}

/// User-defined automatic classification rule matching SMS sender addresses
/// and/or body keywords and routing them to [targetCategoryId].
@immutable
class CustomRule {
  const CustomRule({
    required this.id,
    this.name,
    required this.matchMode,
    this.senderPattern,
    this.keywords = const [],
    required this.targetCategoryId,
    this.isEnabled = true,
    this.applyToContacts = false,
    required this.createdAt,
  });

  /// Real persisted category IDs valid as rule destinations (excludes virtual
  /// `'recent'` and `'starred'` folders).
  static const List<String> allowedTargetCategories = [
    'bank',
    'otp',
    'bill',
    'order',
    'discount',
    'travel',
    'government',
    'operator',
    'promo',
    'suspicious',
    'unknown',
    'contacts',
  ];

  final String id;
  final String? name;
  final CustomRuleMatchMode matchMode;
  final String? senderPattern;
  final List<String> keywords;
  final String targetCategoryId;
  final bool isEnabled;
  final bool applyToContacts;
  final DateTime createdAt;

  /// Splits user-entered comma/Persian-comma/newline separated keywords into a
  /// clean de-duplicated list.
  static List<String> parseKeywords(String raw) {
    final parts = raw.split(RegExp(r'[,،\n]+'));
    final seen = <String>{};
    final result = <String>[];
    for (final part in parts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final normalized = normalizeText(trimmed);
      if (normalized.isEmpty || !seen.add(normalized)) continue;
      result.add(trimmed);
    }
    return result;
  }

  /// Returns `true` when this enabled rule matches the message metadata/body.
  bool matches({
    required String address,
    required String normalizedAddress,
    required String body,
    required bool isContact,
  }) {
    if (!isEnabled) return false;
    if (isContact && !applyToContacts) return false;
    if (!allowedTargetCategories.contains(targetCategoryId)) return false;

    return switch (matchMode) {
      CustomRuleMatchMode.senderOnly =>
        _matchesSender(address, normalizedAddress),
      CustomRuleMatchMode.keywordOnly => _matchesAnyKeyword(body),
      CustomRuleMatchMode.senderAndKeyword =>
        _matchesSender(address, normalizedAddress) && _matchesAnyKeyword(body),
    };
  }

  bool _matchesSender(String rawAddress, String normalizedAddress) {
    final rawPattern = senderPattern?.trim() ?? '';
    if (rawPattern.isEmpty) return false;

    final normalizedPattern = normalizeText(rawPattern);
    final phonePattern = normalizePhone(rawPattern);
    final cleanAddr = normalizeText(rawAddress);
    final cleanPhoneAddr = normalizePhone(rawAddress);
    final cleanPhoneNormAddr = normalizePhone(normalizedAddress);
    final effectivePhoneAddr =
        cleanPhoneNormAddr.isNotEmpty ? cleanPhoneNormAddr : cleanPhoneAddr;

    if (normalizedPattern.isEmpty ||
        phonePattern.isEmpty ||
        phonePattern == '0' ||
        (cleanAddr.isEmpty && effectivePhoneAddr.isEmpty)) {
      return false;
    }

    // Personal 11-digit Iranian mobile numbers require exact normalized equality
    // so short service prefixes (e.g. "1000") cannot match random phone numbers.
    final mobileRegex = RegExp(r'^09\d{9}$');
    if (mobileRegex.hasMatch(phonePattern) ||
        mobileRegex.hasMatch(effectivePhoneAddr)) {
      return effectivePhoneAddr == phonePattern ||
          cleanPhoneAddr == phonePattern;
    }

    if (cleanAddr == normalizedPattern || effectivePhoneAddr == phonePattern) {
      return true;
    }

    return cleanAddr.contains(normalizedPattern) ||
        effectivePhoneAddr.contains(phonePattern);
  }

  bool _matchesAnyKeyword(String body) {
    if (keywords.isEmpty) return false;
    final normalizedBody = normalizeText(body);
    if (normalizedBody.isEmpty) return false;

    for (final keyword in keywords) {
      final normKw = normalizeText(keyword);
      if (normKw.isNotEmpty && normalizedBody.contains(normKw)) {
        return true;
      }
    }
    return false;
  }

  CustomRule copyWith({
    String? id,
    String? name,
    bool clearName = false,
    CustomRuleMatchMode? matchMode,
    String? senderPattern,
    bool clearSender = false,
    List<String>? keywords,
    String? targetCategoryId,
    bool? isEnabled,
    bool? applyToContacts,
    DateTime? createdAt,
  }) {
    return CustomRule(
      id: id ?? this.id,
      name: clearName ? null : (name ?? this.name),
      matchMode: matchMode ?? this.matchMode,
      senderPattern:
          clearSender ? null : (senderPattern ?? this.senderPattern),
      keywords: keywords ?? this.keywords,
      targetCategoryId: targetCategoryId ?? this.targetCategoryId,
      isEnabled: isEnabled ?? this.isEnabled,
      applyToContacts: applyToContacts ?? this.applyToContacts,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (name != null && name!.isNotEmpty) 'name': name,
      'matchMode': matchMode.name,
      if (senderPattern != null && senderPattern!.isNotEmpty)
        'senderPattern': senderPattern,
      'keywords': keywords,
      'targetCategoryId': targetCategoryId,
      'isEnabled': isEnabled,
      'applyToContacts': applyToContacts,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  static CustomRule? fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawTarget = json['targetCategoryId'];
    final rawMode = json['matchMode'];
    if (rawId is! String ||
        rawId.isEmpty ||
        rawTarget is! String ||
        !allowedTargetCategories.contains(rawTarget)) {
      return null;
    }

    final modeRaw = rawMode is String ? rawMode : null;
    final mode = CustomRuleMatchMode.values.firstWhere(
      (m) => m.name == modeRaw,
      orElse: () => CustomRuleMatchMode.senderOnly,
    );

    final rawKeywordsJson = json['keywords'];
    final rawKeywords = rawKeywordsJson is List<dynamic>
        ? rawKeywordsJson
            .whereType<String>()
            .where((k) => k.trim().isNotEmpty)
            .toList()
        : const <String>[];

    final rawCreated = json['createdAt'];
    final createdMs = rawCreated is int ? rawCreated : null;
    final rawName = json['name'];
    final rawSender = json['senderPattern'];
    final rawEnabled = json['isEnabled'];
    final rawContacts = json['applyToContacts'];
    return CustomRule(
      id: rawId,
      name: rawName is String ? rawName : null,
      matchMode: mode,
      senderPattern: rawSender is String ? rawSender : null,
      keywords: rawKeywords,
      targetCategoryId: rawTarget,
      isEnabled: rawEnabled is bool ? rawEnabled : true,
      applyToContacts: rawContacts is bool ? rawContacts : false,
      createdAt: createdMs != null
          ? DateTime.fromMillisecondsSinceEpoch(createdMs)
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomRule && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
