// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Browser-style back/forward history of the places visited in the app.
///
/// Going somewhere new drops the forward entries, like a browser. Places are
/// compared with [samePlace], so visiting the current place again adds
/// nothing. Holds at most [maxLength] entries (the oldest are dropped).
class NavHistory<T> {
  NavHistory(T initial, {required this.samePlace, this.maxLength = 50})
    : assert(maxLength > 0),
      _entries = [initial];

  final bool Function(T a, T b) samePlace;
  final int maxLength;

  final List<T> _entries;
  int _index = 0;

  T get current => _entries[_index];
  bool get canGoBack => _index > 0;
  bool get canGoForward => _index < _entries.length - 1;

  /// Entries in order, oldest first (for tests and debugging).
  List<T> get entries => List.unmodifiable(_entries);
  int get index => _index;

  /// Goes to [entry]. Returns false (and changes nothing) when [entry] is
  /// the current place.
  bool push(T entry) {
    if (samePlace(entry, current)) return false;
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(entry);
    if (_entries.length > maxLength) {
      _entries.removeRange(0, _entries.length - maxLength);
    }
    _index = _entries.length - 1;
    return true;
  }

  /// The previous entry, now current; null if there is none.
  T? back() {
    if (!canGoBack) return null;
    return _entries[--_index];
  }

  /// The next entry, now current; null if there is none.
  T? forward() {
    if (!canGoForward) return null;
    return _entries[++_index];
  }

  /// Drops every entry matching [test] (e.g. a deleted playlist), then merges
  /// neighbours that became the same place. If the current entry goes, the
  /// closest earlier one becomes current (or the next one, if none is left
  /// before it). Never leaves the history empty: if everything matches,
  /// [fallback] becomes the only entry.
  void removeWhere(bool Function(T) test, {required T fallback}) {
    final kept = <T>[];
    var newIndex = -1;
    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final keep = !test(e) && (kept.isEmpty || !samePlace(kept.last, e));
      if (keep) kept.add(e);
      // The current entry maps onto the last kept one at or before it.
      if (i == _index) newIndex = kept.length - 1;
    }
    if (kept.isEmpty) {
      kept.add(fallback);
      newIndex = 0;
    } else if (newIndex < 0) {
      newIndex = 0; // everything before it went; take the next one
    }
    _entries
      ..clear()
      ..addAll(kept);
    _index = newIndex;
  }
}
