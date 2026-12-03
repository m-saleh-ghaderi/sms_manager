import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/custom_rule.dart';

/// Persists, reorders, and manages user-defined SMS classification rules offline
/// and mirrors them to Android native preferences for background notifications.
class CustomRulesController extends ChangeNotifier {
  CustomRulesController({
    SharedPreferences? preferences,
    Future<SharedPreferences> Function()? preferencesProvider,
    MethodChannel? channel,
    List<CustomRule> initialRules = const [],
  })  : _preferencesProvider = preferencesProvider ??
            (preferences != null
                ? () async => preferences
                : SharedPreferences.getInstance),
        _channel = channel ?? const MethodChannel('com.example.sms_manager/sms'),
        _rules = List<CustomRule>.from(initialRules);

  static const String storageKey = 'custom_rules_v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final MethodChannel _channel;

  SharedPreferences? _prefs;
  List<CustomRule> _rules;
  bool _isLoaded = false;

  /// Ordered list of rules (index 0 has the highest evaluation priority).
  List<CustomRule> get rules => List<CustomRule>.unmodifiable(_rules);

  /// Only enabled rules in priority order.
  List<CustomRule> get enabledRules =>
      _rules.where((r) => r.isEnabled).toList(growable: false);

  int get activeCount => _rules.where((r) => r.isEnabled).length;
  bool get isLoaded => _isLoaded;

  Future<void> load() async {
    try {
      final prefs = _prefs ??= await _preferencesProvider();
      final raw = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _rules = decoded
              .whereType<Map<String, dynamic>>()
              .map(CustomRule.fromJson)
              .whereType<CustomRule>()
              .toList();
          notifyListeners();
        }
      }
      await _syncToNative();
    } catch (_) {
      // Fallback cleanly to empty/in-memory rules if prefs fail.
    } finally {
      _isLoaded = true;
    }
  }

  /// Inserts a new rule at the top (highest priority) or end.
  Future<void> addRule(CustomRule rule, {bool insertAtTop = false}) async {
    if (insertAtTop) {
      _rules = [rule, ..._rules];
    } else {
      _rules = [..._rules, rule];
    }
    notifyListeners();
    await _persistAndSync();
  }

  Future<void> updateRule(CustomRule updated) async {
    final idx = _rules.indexWhere((r) => r.id == updated.id);
    if (idx == -1) return;
    final next = List<CustomRule>.from(_rules);
    next[idx] = updated;
    _rules = next;
    notifyListeners();
    await _persistAndSync();
  }

  Future<void> deleteRule(String ruleId) async {
    _rules = _rules.where((r) => r.id != ruleId).toList();
    notifyListeners();
    await _persistAndSync();
  }

  Future<void> toggleRule(String ruleId, bool enabled) async {
    final idx = _rules.indexWhere((r) => r.id == ruleId);
    if (idx == -1) return;
    final next = List<CustomRule>.from(_rules);
    next[idx] = next[idx].copyWith(isEnabled: enabled);
    _rules = next;
    notifyListeners();
    await _persistAndSync();
  }

  /// Moves a rule from [oldIndex] to [targetIndex] (compatible with Flutter's
  /// `ReorderableListView.onReorderItem`).
  Future<void> moveRule(int oldIndex, int targetIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _rules.length ||
        targetIndex < 0 ||
        targetIndex >= _rules.length ||
        oldIndex == targetIndex) {
      return;
    }
    final next = List<CustomRule>.from(_rules);
    final moved = next.removeAt(oldIndex);
    next.insert(targetIndex, moved);
    _rules = next;
    notifyListeners();
    await _persistAndSync();
  }

  /// Moves a rule using raw `onReorder` indices (where downward drops add +1).
  Future<void> reorderRules(int oldIndex, int newIndex) async {
    final targetIndex = oldIndex < newIndex ? newIndex - 1 : newIndex;
    await moveRule(oldIndex, targetIndex);
  }

  Future<void> _persistAndSync() async {
    final encoded = jsonEncode(_rules.map((r) => r.toJson()).toList());
    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setString(storageKey, encoded);
    } catch (_) {
      // Non-fatal: in-memory list remains active.
    }
    await _syncToNative(encoded: encoded);
  }

  Future<void> _syncToNative({String? encoded}) async {
    final payload =
        encoded ?? jsonEncode(_rules.map((r) => r.toJson()).toList());
    try {
      await _channel.invokeMethod<void>(
        'setCustomRules',
        {'rulesJson': payload},
      );
    } catch (_) {
      // Ignored safely in tests or non-Android runtimes.
    }
  }
}
