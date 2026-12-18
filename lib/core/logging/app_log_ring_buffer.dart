import 'package:flutter/foundation.dart';

import 'app_log_entry.dart';

/// Fixed-capacity circular buffer of [AppLogEntry] records with
/// [ChangeNotifier] updates for the in-app Log Viewer UI.
class AppLogRingBuffer extends ChangeNotifier {
  AppLogRingBuffer({this.capacity = defaultCapacity})
    : assert(capacity > 0, 'capacity must be positive'),
      _slots = List<AppLogEntry?>.filled(capacity, null);

  static const int defaultCapacity = 2000;

  final int capacity;
  final List<AppLogEntry?> _slots;

  int _head = 0;
  int _count = 0;
  int _droppedCount = 0;
  List<AppLogEntry>? _cachedSnapshot;
  List<String>? _cachedTags;

  int get length => _count;
  bool get isEmpty => _count == 0;
  bool get isNotEmpty => _count > 0;
  int get droppedCount => _droppedCount;

  /// Appends [entry] in O(1), overwriting the oldest entry when at capacity.
  void add(AppLogEntry entry) {
    final writeIndex = (_head + _count) % capacity;
    _slots[writeIndex] = entry;
    if (_count < capacity) {
      _count++;
    } else {
      _head = (_head + 1) % capacity;
      _droppedCount++;
    }
    _cachedSnapshot = null;
    _cachedTags = null;
    notifyListeners();
  }

  /// Returns an unmodifiable chronological snapshot (oldest to newest).
  List<AppLogEntry> get entries {
    final cached = _cachedSnapshot;
    if (cached != null) return cached;
    if (_count == 0) {
      return _cachedSnapshot = const <AppLogEntry>[];
    }
    final list = List<AppLogEntry>.generate(
      _count,
      (i) => _slots[(_head + i) % capacity]!,
      growable: false,
    );
    return _cachedSnapshot = List<AppLogEntry>.unmodifiable(list);
  }

  /// Returns sorted distinct tags currently present in the buffer.
  List<String> get distinctTags {
    final cached = _cachedTags;
    if (cached != null) return cached;
    if (_count == 0) {
      return _cachedTags = const <String>[];
    }
    final set = <String>{};
    for (var i = 0; i < _count; i++) {
      final tag = _slots[(_head + i) % capacity]!.tag;
      if (tag.isNotEmpty) {
        set.add(tag);
      }
    }
    final sorted = set.toList()..sort();
    return _cachedTags = List<String>.unmodifiable(sorted);
  }

  /// Clears all buffered entries and resets counters.
  void clear() {
    if (_count == 0 && _droppedCount == 0) return;
    _slots.fillRange(0, capacity, null);
    _head = 0;
    _count = 0;
    _droppedCount = 0;
    _cachedSnapshot = const <AppLogEntry>[];
    _cachedTags = const <String>[];
    notifyListeners();
  }
}
