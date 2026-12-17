import 'package:flutter/foundation.dart';

const Map<String, String> _serviceSyncIdAliases = <String, String>{
  'extra_library_traffic': 'library_traffic',
  'extra_cloud': 'cloud',
  'extra_hall': 'hall',
  'extra_career': 'career',
  'extra_bus': 'campus_bus',
  'registrar': 'grades',
};

/// Normalizes a campus service identifier by trimming whitespace and resolving
/// known aliases (e.g. `'extra_hall' -> 'hall'`, `'extra_bus' -> 'campus_bus'`,
/// `'registrar' -> 'grades'`) to their canonical key.
String normalizeServiceSyncId(String serviceId) {
  final trimmed = serviceId.trim();
  return _serviceSyncIdAliases[trimmed] ?? trimmed;
}

/// Pure UI invalidation signal bus for campus service data.
///
/// Stores **zero** business records or cached payloads—Rust remains the sole
/// source of truth for all service caches. When any page or runtime gateway
/// completes a live read/refresh or mutation that updates Rust's cache for a
/// [serviceId], it calls [notifyUpdated] so mounted overview cards and sibling
/// views can immediately re-peek the updated Rust cache without issuing
/// redundant network requests.
class ServiceDataSyncBus extends ChangeNotifier {
  ServiceDataSyncBus();

  static final ServiceDataSyncBus instance = ServiceDataSyncBus();

  final Map<String, int> _revisions = <String, int>{};
  int _resetGeneration = 0;

  /// Monotonically increasing counter incremented on every [reset] call so
  /// listeners can distinguish a cache/session clear from an initial zero
  /// revision.
  int get resetGeneration => _resetGeneration;

  /// Returns the monotonically increasing revision counter for [serviceId].
  int revisionOf(String serviceId) {
    final key = normalizeServiceSyncId(serviceId);
    if (key.isEmpty) return 0;
    return _revisions[key] ?? 0;
  }

  /// Marks [serviceId] as having fresh data in Rust and notifies listeners.
  void notifyUpdated(String serviceId) {
    final key = normalizeServiceSyncId(serviceId);
    if (key.isEmpty) return;
    _revisions[key] = (_revisions[key] ?? 0) + 1;
    notifyListeners();
  }

  /// Marks multiple [serviceIds] as updated in a single notification pass.
  void notifyMany(Iterable<String> serviceIds) {
    final seen = <String>{};
    for (final raw in serviceIds) {
      final key = normalizeServiceSyncId(raw);
      if (key.isEmpty || !seen.add(key)) continue;
      _revisions[key] = (_revisions[key] ?? 0) + 1;
    }
    if (seen.isNotEmpty) {
      notifyListeners();
    }
  }

  /// Resets all tracked revisions (e.g., on logout or account switch).
  void reset() {
    _revisions.clear();
    _resetGeneration++;
    notifyListeners();
  }
}
