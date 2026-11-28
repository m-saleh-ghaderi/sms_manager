import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/category_info.dart';
import '../constants/app_constants.dart';

/// Persists and applies the user's custom category display order locally.
///
/// Follows Single Responsibility Principle (SRP): solely responsible for
/// loading, normalizing, saving, and applying category ordering on top of
/// [AppConstants.mockCategories].
class CategoryOrderService {
  CategoryOrderService({
    SharedPreferences? preferences,
    Future<SharedPreferences> Function()? preferencesProvider,
    List<String>? defaultOrder,
  })  : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance,
        _defaultOrder = List<String>.unmodifiable(
          defaultOrder ??
              AppConstants.mockCategories.map((category) => category.id),
        ) {
    _preferences = preferences;
  }

  static const String _storageKey = 'category_order_v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final List<String> _defaultOrder;

  SharedPreferences? _preferences;
  List<String>? _cachedOrder;
  bool _isLoaded = false;

  /// Whether persisted preferences have already been loaded into memory.
  bool get isLoaded => _isLoaded;

  /// Loads the saved category order from [SharedPreferences] into memory.
  ///
  /// Safe to call multiple times; disk read errors fall back to [_defaultOrder].
  Future<void> load() async {
    try {
      final prefs = _preferences ??= await _preferencesProvider();
      final saved = prefs.getStringList(_storageKey);
      _cachedOrder = normalizeOrder(saved);
    } catch (_) {
      // Non-fatal: fallback cleanly to default category order.
      _cachedOrder ??= List<String>.from(_defaultOrder);
    } finally {
      _isLoaded = true;
    }
  }

  /// Returns the current ordered list of category IDs.
  ///
  /// If [preferences] was injected synchronously or [load] has completed,
  /// returns the normalized persisted order; otherwise returns [_defaultOrder].
  List<String> loadOrder() {
    if (_cachedOrder != null) {
      return List<String>.from(_cachedOrder!);
    }

    if (_preferences != null) {
      final saved = _preferences!.getStringList(_storageKey);
      _cachedOrder = normalizeOrder(saved);
      _isLoaded = true;
      return List<String>.from(_cachedOrder!);
    }

    return List<String>.from(_defaultOrder);
  }

  /// Saves [orderedIds] in memory immediately and persists them locally.
  Future<void> saveOrder(List<String> orderedIds) async {
    final normalized = normalizeOrder(orderedIds);
    _cachedOrder = normalized;
    _isLoaded = true;

    try {
      final prefs = _preferences ??= await _preferencesProvider();
      await prefs.setStringList(_storageKey, normalized);
    } catch (_) {
      // Non-fatal: in-memory order stays updated even if disk write fails.
    }
  }

  /// Orders [categories] according to [orderIds] (or [loadOrder] if omitted).
  ///
  /// Any category in [categories] not present in [orderIds] is appended at the
  /// end in its original relative order.
  List<CategoryInfo> applyOrder(
    List<CategoryInfo> categories, [
    List<String>? orderIds,
  ]) {
    final effectiveOrder = orderIds ?? loadOrder();
    final byId = {for (final category in categories) category.id: category};
    final result = <CategoryInfo>[];
    final seen = <String>{};

    for (final id in effectiveOrder) {
      final category = byId[id];
      if (category != null && seen.add(id)) {
        result.add(category);
      }
    }

    for (final category in categories) {
      if (seen.add(category.id)) {
        result.add(category);
      }
    }

    return result;
  }

  /// Normalizes [savedIds] against [_defaultOrder]:
  /// drops unknown or duplicate IDs and appends any missing default IDs.
  List<String> normalizeOrder(List<String>? savedIds) {
    if (savedIds == null || savedIds.isEmpty) {
      return List<String>.from(_defaultOrder);
    }

    final validIds = _defaultOrder.toSet();
    final result = <String>[];
    final seen = <String>{};

    for (final id in savedIds) {
      if (validIds.contains(id) && seen.add(id)) {
        result.add(id);
      }
    }

    for (final id in _defaultOrder) {
      if (seen.add(id)) {
        result.add(id);
      }
    }

    return result;
  }
}
