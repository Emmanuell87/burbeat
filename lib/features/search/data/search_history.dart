// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import 'package:burbeat/core/database/settings_service.dart';

/// Recent text searches, most recent first, persisted in [SettingsService].
///
/// - Case-insensitive de-duplication: searching again moves it to the top.
/// - Keeps at most [maxItems].
class SearchHistory extends ChangeNotifier {
  SearchHistory(this._settings) : _items = List.of(_settings.searchHistory);

  static const int maxItems = 10;

  final SettingsService _settings;
  final List<String> _items;

  List<String> get items => List.unmodifiable(_items);

  void add(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    _items.removeWhere((e) => _key(e) == _key(q));
    _items.insert(0, q);
    if (_items.length > maxItems) _items.removeRange(maxItems, _items.length);
    _changed();
  }

  void remove(String query) {
    final before = _items.length;
    _items.removeWhere((e) => _key(e) == _key(query));
    if (_items.length != before) _changed();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    _changed();
  }

  /// Entries containing [text] (case-insensitive); all of them when empty.
  List<String> matching(String text) {
    final t = _key(text);
    if (t.isEmpty) return items;
    return _items.where((e) => _key(e).contains(t)).toList();
  }

  static String _key(String s) => s.trim().toLowerCase();

  void _changed() {
    _settings.setSearchHistory(List.of(_items));
    notifyListeners();
  }
}
