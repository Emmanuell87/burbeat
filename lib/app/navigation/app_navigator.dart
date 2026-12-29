// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import '../../features/search/models/search_result.dart';
import 'nav_history.dart';

/// Places in the app. [search] shows YouTube Music results (not the
/// library), so no section is highlighted there.
enum AppRoute { home, library, playlists, settings, search }

/// One place in the navigation history: a section, a playlist, the
/// results of a search (kept, so going back shows them again at once),
/// (phone) typing a search, or a page of Settings.
class NavEntry {
  NavEntry(
    this.route, {
    this.playlistId,
    this.searchQuery,
    this.typing,
    this.settingsPage,
  }) : id = _nextId++;

  static int _nextId = 0;

  /// Unique per visit: keys the scroll offset that going back restores.
  final int id;
  final AppRoute route;
  final int? playlistId;
  final String? searchQuery;

  /// The phone's typing page, opened with this text (null: not typing).
  final String? typing;

  /// The Settings page open (a SettingsCategory's name; null: the list on
  /// the phone, the first page on desktop).
  final String? settingsPage;

  /// Filled in when the search finishes (empty if it failed).
  List<SearchResult>? searchResults;

  /// A pasted link to an album or playlist: what it is ([searchResults]
  /// are its songs).
  LinkCollection? searchCollection;

  static bool samePlace(NavEntry a, NavEntry b) =>
      a.route == b.route &&
      a.playlistId == b.playlistId &&
      a.searchQuery == b.searchQuery &&
      a.settingsPage == b.settingsPage &&
      (a.typing == null) == (b.typing == null);
}

/// Where the user is in the app, with a browser-style back/forward history.
///
/// Shared by every shell (desktop, mobile): each one draws [current] its own
/// way and listens to redraw when it changes. Notifies only when the place
/// changes.
class AppNavigator extends ChangeNotifier {
  AppNavigator({AppRoute start = AppRoute.library})
    : _history = NavHistory<NavEntry>(
        NavEntry(start),
        samePlace: NavEntry.samePlace,
      );

  final NavHistory<NavEntry> _history;

  NavEntry get current => _history.current;
  bool get canGoBack => _history.canGoBack;
  bool get canGoForward => _history.canGoForward;

  /// Goes to [entry], a new visit (its lists start at the top). Returns
  /// false, and changes nothing, if that place is already on screen.
  bool go(NavEntry entry) {
    if (!_history.push(entry)) return false;
    notifyListeners();
    return true;
  }

  /// Goes to a section (Home, Library…).
  bool goTo(AppRoute route) => go(NavEntry(route));

  void back() {
    if (_history.back() != null) notifyListeners();
  }

  void forward() {
    if (_history.forward() != null) notifyListeners();
  }

  /// A new visit to the last place before the search(es) on screen (the
  /// library if the history holds nothing else).
  void leaveSearch() {
    final before = _history.entries
        .take(_history.index + 1)
        .lastWhere(
          (e) => e.route != AppRoute.search,
          orElse: () => NavEntry(AppRoute.library),
        );
    go(NavEntry(before.route, playlistId: before.playlistId));
  }

  /// Drops a deleted playlist from the history; the current place becomes
  /// where that leaves the user (usually the playlists grid they opened it
  /// from).
  void forgetPlaylist(int id) {
    _history.removeWhere(
      (e) => e.playlistId == id,
      fallback: NavEntry(AppRoute.playlists),
    );
    notifyListeners();
  }
}
