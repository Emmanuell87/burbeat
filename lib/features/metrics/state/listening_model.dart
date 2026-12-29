// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/models/song.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../data/play_log.dart';

/// What Home and Search show of the listening here: the songs played last
/// and the ones played most in the last [topDays] days.
class ListeningModel extends ChangeNotifier {
  ListeningModel({
    required PlayLog log,
    required LibraryModel library,
    DateTime Function()? clock,
    this.recentCount = 20,
    this.topCount = 20,
    this.topDays = 30,
    this.settle = const Duration(seconds: 2),
  }) : _log = log,
       _library = library,
       _clock = clock ?? DateTime.now;

  final PlayLog _log;
  final LibraryModel _library;
  final DateTime Function() _clock;
  final int recentCount;
  final int topCount;
  final int topDays;

  /// A play just counted: the lists load again this long after (others may
  /// follow).
  final Duration settle;

  List<PlayedSong> _recent = const [];
  List<PlayedSong> _top = const [];
  bool _loaded = false;
  Timer? _soon;

  /// The songs played last, newest first.
  List<PlayedSong> get recent => _recent;

  /// The songs played most lately, most first.
  List<PlayedSong> get top => _top;

  /// Whether they were read at least once.
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final recent = await _log.recent(limit: recentCount);
      final top = await _log.top(
        since: _clock().subtract(Duration(days: topDays)),
        limit: topCount,
      );
      _recent = recent;
      _top = top;
      _loaded = true;
      notifyListeners();
    } catch (e) {
      logW('[Plays] not read: $e');
    }
  }

  /// A play counted: load the lists again soon.
  void changed() {
    _soon?.cancel();
    _soon = Timer(settle, load);
  }

  /// Forgets what was listened to.
  Future<void> clear() async {
    await _log.clear();
    await load();
  }

  /// The song to play for [p]: the library's if it's there (downloaded, or
  /// from the shared library), else streamed with its name then.
  Song songFor(PlayedSong p) {
    for (final s in _library.songs) {
      if (s.youtubeId == p.youtubeId) return s;
    }
    return Song.stream(
      youtubeId: p.youtubeId,
      title: p.title,
      author: p.author,
      thumbnailUrl: coverOf(p),
    );
  }

  /// [p]'s cover as a file here, if it's still there.
  static String? coverOf(PlayedSong p) {
    final t = p.thumbnail;
    if (t == null || t.isEmpty || t.startsWith('http')) return null;
    return File(t).existsSync() ? t : null;
  }

  List<Song> songsFor(List<PlayedSong> list) => [
    for (final p in list) songFor(p),
  ];

  @override
  void dispose() {
    _soon?.cancel();
    super.dispose();
  }
}
