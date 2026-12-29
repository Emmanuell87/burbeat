// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import '../../core/models/playlist.dart';
import '../../core/models/song.dart';
import '../../features/playlists/state/playlists_model.dart';
import 'app_navigator.dart';

/// The place on screen: what [AppNavigator] points to, once it's ready to
/// show.
///
/// Going to a playlist reads its songs first (it then becomes
/// [PlaylistsModel.open]), so its list is complete when it appears and its
/// scroll offset can be restored; meanwhile the previous place stays. A
/// playlist that no longer exists is dropped from the history. Shared by
/// every shell: each one draws [entry] its own way.
class CurrentPlace extends ChangeNotifier {
  CurrentPlace(this._nav, this._playlists) : _entry = _nav.current {
    _nav.addListener(_onNavigated);
  }

  final AppNavigator _nav;
  final PlaylistsModel _playlists;

  NavEntry _entry;

  /// Bumped on every navigation, so a slow one (reading a playlist) that
  /// was overtaken doesn't put its place on screen.
  int _token = 0;
  bool _disposed = false;

  /// The visit on screen. Its search results ([NavEntry.searchResults])
  /// fill in when its search finishes.
  NavEntry get entry => _entry;
  AppRoute get route => _entry.route;

  Future<void> _onNavigated() async {
    final entry = _nav.current;
    final token = ++_token;
    Playlist? playlist;
    var songs = <Song>[];
    final id = entry.playlistId;
    if (id != null) {
      playlist = _playlists.byId(id);
      if (playlist == null) return _nav.forgetPlaylist(id); // deleted
      songs = await _playlists.readSongs(id);
      if (_disposed || token != _token) return;
    }
    _playlists.setOpen(playlist, songs);
    _entry = entry;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _nav.removeListener(_onNavigated);
    super.dispose();
  }
}
