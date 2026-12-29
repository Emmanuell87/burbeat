// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/search_result.dart';

/// What the suggestions request returns: completions of the text, and songs
/// YouTube Music suggests for it.
typedef SuggestionsAnswer = ({List<String> texts, List<SearchResult> songs});

/// "As you type" suggestions for the search field.
///
/// - Debounced: only asks after [debounce] without typing.
/// - Stale-safe: a slow answer for an old query never overwrites a newer one.
/// - [fetch] must not throw (return empty lists on failure).
class SearchSuggestions extends ChangeNotifier {
  /// Texts only.
  SearchSuggestions(
    Future<List<String>> Function(String query) fetch, {
    Duration debounce = const Duration(milliseconds: 250),
  }) : this.withSongs(
         (q) async => (texts: await fetch(q), songs: const <SearchResult>[]),
         debounce: debounce,
       );

  /// Texts and songs.
  SearchSuggestions.withSongs(
    this._fetch, {
    this.debounce = const Duration(milliseconds: 250),
  });

  final Future<SuggestionsAnswer> Function(String query) _fetch;
  final Duration debounce;

  Timer? _timer;
  int _requestId = 0;
  List<String> _items = const [];
  List<SearchResult> _songs = const [];
  bool _disposed = false;

  /// Completions of the text being typed.
  List<String> get items => _items;

  /// Songs suggested for it.
  List<SearchResult> get songs => _songs;

  /// Call on every text change. Empty text clears the suggestions.
  void update(String text) {
    _timer?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      clear();
      return;
    }
    _timer = Timer(debounce, () => _load(query));
  }

  Future<void> _load(String query) async {
    final id = ++_requestId;
    final result = await _fetch(query);
    if (_disposed || id != _requestId) return; // superseded
    _items = List.unmodifiable(result.texts);
    _songs = List.unmodifiable(result.songs);
    notifyListeners();
  }

  void clear() {
    _timer?.cancel();
    _requestId++; // drop answers still in flight
    if (_items.isEmpty && _songs.isEmpty) return;
    _items = const [];
    _songs = const [];
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
