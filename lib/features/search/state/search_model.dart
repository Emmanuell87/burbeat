// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../core/database/settings_service.dart';
import '../../downloads/data/download_service.dart';
import '../../downloads/data/util.dart';
import '../data/search_history.dart';
import '../data/search_suggestions.dart';
import '../models/search_result.dart';

/// Searching YouTube Music, with the recent searches and the "as you type"
/// suggestions of the search field.
///
/// Shared by every shell. A search is a place in the navigation history;
/// its results are kept on that visit ([NavEntry.searchResults]), so going
/// back shows them again at once.
class SearchModel extends ChangeNotifier {
  SearchModel({
    required DownloadService api,
    required SettingsService settings,
    required AppNavigator nav,
  }) : _api = api,
       _nav = nav,
       history = SearchHistory(settings),
       suggestions = SearchSuggestions.withSongs(api.suggestions);

  final DownloadService _api;
  final AppNavigator _nav;

  /// Recent text searches (not pasted links).
  final SearchHistory history;

  /// Suggestions for what's being typed.
  final SearchSuggestions suggestions;

  bool _searching = false;
  String _lastText = '';

  /// A search is running.
  bool get isSearching => _searching;

  /// Whether [text] is a YouTube link (to download) rather than a search.
  static bool looksLikeLink(String text) =>
      text.contains('youtube.com/') || text.contains('youtu.be/');

  /// Call on every change of the search field: asks for suggestions when
  /// the text (not just the cursor) changed, and not for links.
  void textChanged(String text) {
    if (text == _lastText) return;
    _lastText = text;
    if (looksLikeLink(text)) {
      suggestions.clear();
    } else {
      suggestions.update(text);
    }
  }

  /// The app set the field's text (nobody typed): no suggestions for it.
  void textSet(String text) {
    _lastText = text;
    suggestions.clear();
  }

  /// Searches for [query] and goes to its results (the same search again
  /// refreshes the visit on screen instead of adding one). Remembered in
  /// the recent searches. Throws if the search failed; the visit then has
  /// no results.
  ///
  /// A pasted link ([looksLikeLink]) shows its song, the only result (none
  /// if it isn't a single song YouTube has), or an album's or playlist's
  /// songs ([NavEntry.searchCollection]); links aren't remembered.
  Future<void> search(String query) async {
    final link = looksLikeLink(query);
    if (!link) history.add(query);
    final entry = NavEntry(AppRoute.search, searchQuery: query);
    final target = _nav.go(entry) ? entry : _nav.current;
    target.searchResults = null;
    _searching = true;
    notifyListeners();

    Object? error;
    List<SearchResult> results;
    try {
      final listId = link ? youtubeListId(query) : null;
      if (listId != null) {
        final collection = await _api.collectionOfLink(listId);
        target.searchCollection = collection;
        results = collection?.songs ?? [];
      } else if (link) {
        final id = youtubeVideoId(query);
        final song = id == null ? null : await _api.songOfLink(id);
        results = [?song];
      } else {
        results = await _api.searchYoutube(query);
      }
    } catch (e) {
      results = [];
      error = e;
    }
    target.searchResults = results;
    _searching = false;
    notifyListeners();
    if (error != null) throw error;
  }

  @override
  void dispose() {
    history.dispose();
    suggestions.dispose();
    super.dispose();
  }
}
