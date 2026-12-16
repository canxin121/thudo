import 'package:flutter/foundation.dart';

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
  int revisionOf(String serviceId) => _revisions[serviceId] ?? 0;

  /// Marks [serviceId] as having fresh data in Rust and notifies listeners.
  void notifyUpdated(String serviceId) {
    final key = serviceId.trim();
    if (key.isEmpty) return;
    _revisions[key] = (_revisions[key] ?? 0) + 1;
    notifyListeners();
  }

  /// Marks multiple [serviceIds] as updated in a single notification pass.
  void notifyMany(Iterable<String> serviceIds) {
    var changed = false;
    for (final raw in serviceIds) {
      final key = raw.trim();
      if (key.isEmpty) continue;
      _revisions[key] = (_revisions[key] ?? 0) + 1;
      changed = true;
    }
    if (changed) {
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
