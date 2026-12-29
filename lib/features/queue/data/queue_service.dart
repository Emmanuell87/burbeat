// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/data/queue_persist.dart';

/// Playback queue with two sources:
/// - upNext: user-priority FIFO (no shuffle, consumed after play)
/// - base: album/playlist (baseOriginal canonical, baseActive current order)
/// repeat=All restarts from baseOriginal (or reshuffled).
class QueueService {
  // --- Base lists ---
  final List<Song> _baseOriginal = <Song>[];
  List<Song> _baseActive = <Song>[];
  int _baseIndex = -1; // index into _baseActive for base-driven playback

  // --- User-priority queue (FIFO) ---
  final List<Song> _upNext = <Song>[];

  // --- Current & mode ---
  Song? _current;
  bool _currentFromUpNext = false;

  bool _shuffle = false; // applies only to base
  RepeatMode _repeat = RepeatMode.off;

  // --- History for previous() ---
  // Stores enough context to restore previous current & base index/source
  final List<_HistoryEntry> _history = <_HistoryEntry>[];

  final Random _rng = Random();

  // --- Read API ---
  Song? get current => _current;

  bool get shuffleEnabled => _shuffle;

  RepeatMode get repeatMode => _repeat;

  List<Song> get upNext => List.unmodifiable(_upNext);

  List<Song> get baseOriginal => List.unmodifiable(_baseOriginal);

  List<Song> get baseActive => List.unmodifiable(_baseActive);

  int get baseIndex => _baseIndex;

  bool get isEmpty =>
      _baseActive.isEmpty && _upNext.isEmpty && _current == null;

  // --- Setup ---

  /// Load a new base queue. Resets shuffle OFF, clears upNext & history.
  /// startAt selects the initial current from base.
  Song? setBaseQueue(List<Song> songs, {int startAt = 0}) {
    _shuffle = false;
    _history.clear();
    _upNext.clear();

    _baseOriginal
      ..clear()
      ..addAll(songs);

    _baseActive = List<Song>.from(_baseOriginal);

    if (_baseActive.isEmpty) {
      _baseIndex = -1;
      _current = null;
      _currentFromUpNext = false;
      return _current;
    }

    _baseIndex = startAt.clamp(0, _baseActive.length - 1);
    _current = _baseActive[_baseIndex];
    _currentFromUpNext = false;
    return _current;
  }

  /// Shows another device's queue: [songs] in the order they play there, at
  /// [index], then its [upNext]. The songs already here stay the same
  /// instances: the UI tells its rows apart by them, so only what changed
  /// there moves here.
  void mirror(
    List<Song> songs, {
    required int index,
    List<Song> upNext = const [],
  }) {
    final at = songs.isEmpty ? -1 : index.clamp(0, songs.length - 1);
    // What was here, by where it was. Songs leave from the front, so the
    // last of a repeated one is the one that stays.
    final tail = _baseActive.sublist(
      (_baseIndex + 1).clamp(0, _baseActive.length),
    );
    final past = _baseActive.sublist(
      0,
      _baseIndex.clamp(0, _baseActive.length),
    );
    final queued = List.of(_upNext);
    final playing = [?_current];
    Song mine(Song s, List<List<Song>> places) {
      for (final place in places) {
        final i = place.lastIndexWhere(
          (o) =>
              o == s &&
              o.filePath == s.filePath &&
              o.thumbnailUrl == s.thumbnailUrl,
        );
        if (i >= 0) return place.removeAt(i);
      }
      return s.copyWith();
    }

    final stays = at == _baseIndex && !_currentFromUpNext;
    final nextUp = [
      for (final s in upNext.reversed) mine(s, [queued]),
    ].reversed.toList();
    final nextTail = [
      for (final s in songs.sublist(at + 1).reversed)
        mine(s, [tail, if (!stays) playing, queued, past]),
    ].reversed.toList();
    final now = at < 0
        ? null
        : mine(
            songs[at],
            stays
                ? [playing, queued, tail, past]
                : [queued, tail, playing, past],
          );
    final before = [
      if (at > 0)
        for (final s in songs.sublist(0, at).reversed)
          mine(s, [past, playing, tail, queued]),
    ].reversed;

    _shuffle = false;
    _history.clear();
    _baseActive = [...before, ?now, ...nextTail];
    _baseOriginal
      ..clear()
      ..addAll(_baseActive);
    _baseIndex = at;
    _current = now;
    _currentFromUpNext = false;
    _upNext
      ..clear()
      ..addAll(nextUp);
  }

  /// Adds [songs] at the end of the base (a radio filling up after its
  /// song). With shuffle on they go in shuffled, after the current one.
  void appendToBase(List<Song> songs) {
    if (songs.isEmpty) return;
    _baseOriginal.addAll(songs);
    if (!_shuffle) {
      _baseActive.addAll(songs);
      return;
    }
    final rest = _baseActive.sublist(_baseIndex + 1)
      ..addAll(songs)
      ..shuffle(_rng);
    _baseActive = [..._baseActive.sublist(0, _baseIndex + 1), ...rest];
  }

  // --- UpNext operations ---

  void enqueueUpNext(Song s) {
    // Store a distinct instance per entry so duplicates (same youtubeId queued
    // multiple times) have unique object identity. The UI relies on
    // `identical()` to track each row precisely through inserts/removes/moves
    // (content-based matching can't disambiguate duplicates).
    _upNext.add(s.copyWith());
  }

  /// Insert at the front of Up Next, so [s] plays right after the current
  /// track. Distinct instance per entry, same as [enqueueUpNext].
  void playNext(Song s) {
    _upNext.insert(0, s.copyWith());
  }

  bool removeUpNextAt(int i) {
    if (i < 0 || i >= _upNext.length) return false;
    _upNext.removeAt(i);
    return true;
  }

  bool removeBaseAt(int index) {
    if (index < 0 || index >= _baseActive.length) return false;
    final s = _baseActive.removeAt(index);
    if (!_currentFromUpNext && _current != null && _baseIndex > index) {
      _baseIndex -= 1;
    }
    if (!_shuffle) _baseOriginal.remove(s);
    return true;
  }

  /// Takes out of the base every song that [matches], but the current one;
  /// Up Next keeps its own.
  void removeFromBase(bool Function(Song) matches) {
    final cur = _current?.youtubeId;
    _baseIndex = _dropFromBase((s) => matches(s) && s.youtubeId != cur) - 1;
  }

  /// Takes the songs that [matches] out of the base and the history. Returns
  /// how many are left up to the base position: once the matches are gone,
  /// the base position is just before that (if its song stays) and the next
  /// base song is there (also when the current one goes).
  int _dropFromBase(bool Function(Song) matches) {
    _baseOriginal.removeWhere(matches);
    final active = _baseActive;
    var left = 0;
    for (var i = 0; i <= _baseIndex && i < active.length; i++) {
      if (!matches(active[i])) left++;
    }
    _baseActive = active.where((s) => !matches(s)).toList();

    // History points at base positions: re-find them, drop the removed.
    final history = List.of(_history);
    _history.clear();
    for (final h in history) {
      if (matches(h.song)) continue;
      _history.add(
        _HistoryEntry(h.song, h.fromUpNext, _baseActive.indexOf(h.song)),
      );
    }
    return left;
  }

  void clearUpNext() {
    _upNext.clear();
  }

  /// Takes every song that [matches] out of the queue (base, Up Next and
  /// history), e.g. a song deleted from the library.
  ///
  /// If it was the current song, the queue moves on as if it had ended:
  /// Up Next first, then the next base song (wrapping with repeat all).
  /// At the end of the base it steps back to the song before it instead
  /// ([steppedBack]). [current] is null when nothing is left.
  ({bool currentRemoved, Song? current, bool steppedBack}) removeWhere(
    bool Function(Song) matches,
  ) {
    final cur = _current;
    final wasCurrent = cur != null && matches(cur);

    _upNext.removeWhere(matches);
    final nextBase = _dropFromBase(matches);
    if (!wasCurrent) _baseIndex = nextBase - 1;

    if (!wasCurrent) {
      return (currentRemoved: false, current: _current, steppedBack: false);
    }

    if (_upNext.isNotEmpty) {
      _current = _upNext.removeAt(0);
      _currentFromUpNext = true;
      _baseIndex = nextBase - 1;
      return (currentRemoved: true, current: _current, steppedBack: false);
    }
    if (_baseActive.isEmpty) {
      _current = null;
      _currentFromUpNext = false;
      _baseIndex = -1;
      return (currentRemoved: true, current: null, steppedBack: false);
    }
    var steppedBack = false;
    var i = nextBase;
    if (i >= _baseActive.length) {
      if (_repeat == RepeatMode.all) {
        i = 0;
      } else {
        i = _baseActive.length - 1; // the one before it
        steppedBack = true;
      }
    }
    _baseIndex = i;
    _current = _baseActive[i];
    _currentFromUpNext = false;
    return (currentRemoved: true, current: _current, steppedBack: steppedBack);
  }

  /// Reorder an item within the Up Next (user-priority) queue.
  void moveUpNext(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= _upNext.length ||
        to >= _upNext.length) {
      return;
    }
    final s = _upNext.removeAt(from);
    _upNext.insert(to, s);
  }

  /// Load [songs] to play shuffled ("Shuffle" buttons): shuffle ON, a
  /// random song first and the rest after it in random order. Turning
  /// shuffle off goes back to [songs]' order from the current song.
  Song? setBaseQueueShuffled(List<Song> songs) {
    if (songs.isEmpty) return setBaseQueue(songs);
    final cur = setBaseQueue(songs, startAt: _rng.nextInt(songs.length))!;
    final others = List<Song>.from(_baseOriginal)..removeAt(_baseIndex);
    others.shuffle(_rng);
    _shuffle = true;
    _baseActive = [cur, ...others];
    _baseIndex = 0;
    return cur;
  }

  // --- Shuffle base (toggle) ---

  void setShuffle(bool enable) {
    if (enable == _shuffle) return;
    _shuffle = enable;

    if (_baseOriginal.isEmpty) return;

    final cur = _current;
    if (!_shuffle) {
      // Restore canonical order and reposition baseIndex at current
      _baseActive = List<Song>.from(_baseOriginal);
      if (cur == null) {
        _baseIndex = _baseActive.isEmpty ? -1 : 0;
      } else {
        final idx = _baseActive.indexOf(cur);
        _baseIndex = idx >= 0 ? idx : 0;
      }
      return;
    }

    // Shuffle ON: re-create baseActive, keeping current in place when possible
    final others = List<Song>.from(_baseOriginal);
    if (cur != null) {
      others.remove(cur);
    }
    others.shuffle(_rng);

    if (cur == null) {
      _baseActive = others;
      _baseIndex = _baseActive.isEmpty ? -1 : 0;
    } else {
      // keep current at its current index when feasible
      final pinnedIndex = (_baseIndex >= 0 && _baseIndex < _baseOriginal.length)
          ? _baseIndex
          : 0;
      _baseActive = List<Song>.from(others);
      _baseActive.insert(pinnedIndex, cur);
      _baseIndex = pinnedIndex;
    }
  }

  // Optional: reshuffle while ON (without toggling OFF first).
  void reshuffle() {
    if (!_shuffle) return;
    setShuffle(true); // reuse logic
  }

  void setRepeat(RepeatMode m) {
    _repeat = m;
  }

  /// Move a track within the *active* base order.
  /// - Always reorders `baseActive` (even if shuffle is ON).
  /// - If shuffle is OFF, also reflects the change into `baseOriginal`
  ///   so the new order becomes the canonical one.
  /// - Keeps `_baseIndex` coherent relative to the current track.
  void moveBase(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= _baseActive.length ||
        to >= _baseActive.length) {
      return;
    }

    final s = _baseActive.removeAt(from);
    _baseActive.insert(to, s);

    // Keep base index coherent around the current selection (only matters if current is from base)
    if (!_currentFromUpNext && _current != null) {
      if (from == _baseIndex) {
        _baseIndex = to;
      } else if (from < _baseIndex && to >= _baseIndex) {
        _baseIndex -= 1;
      } else if (from > _baseIndex && to <= _baseIndex) {
        _baseIndex += 1;
      }
    }

    // If shuffle is OFF, baseActive == baseOriginal → also persist in baseOriginal
    if (!_shuffle) {
      final bf = _baseOriginal.indexOf(s);
      if (bf >= 0) {
        _baseOriginal.removeAt(bf);
        _baseOriginal.insert(to, s);
      }
    }
  }

  // --- Navigation ---

  /// Jump to a specific index in the active base order and set it as current.
  /// Pushes previous current into history so `previous()` works.
  /// Returns the new current (or the same if index points to it).
  Song? playAt(int index) {
    if (_baseActive.isEmpty) return _current;

    final i = index.clamp(0, _baseActive.length - 1);
    final target = _baseActive[i];

    // If already on this base track at same index, no-op.
    if (_current != null &&
        !_currentFromUpNext &&
        _baseIndex == i &&
        _current == target) {
      return _current;
    }

    if (_current != null) {
      _pushHistory(_current!, _currentFromUpNext, _baseIndex);
    }

    _current = target;
    _currentFromUpNext = false; // explicit: selected from base, not upNext
    _baseIndex = i;
    return _current;
  }

  /// Promote a specific UpNext item to play immediately.
  /// Discards all items before [i] (the user explicitly skipped them),
  /// removes the selected item, pushes current into history, sets it as current.
  Song? playNowFromUpNextAt(int i) {
    if (i < 0 || i >= _upNext.length) return _current;
    // Drop everything before the selected index — skipped by user intent.
    if (i > 0) _upNext.removeRange(0, i);
    final s = _upNext.removeAt(0);

    if (_current != null) {
      _pushHistory(_current!, _currentFromUpNext, _baseIndex);
    }

    _current = s;
    _currentFromUpNext = true; // came from UpNext
    return _current;
  }

  /// Advance to next track considering UpNext priority & repeat rules.
  /// Returns the new current (or null if no advance).
  /// The song [next] would move to, without moving (null at the end of the
  /// queue). With repeat one it's the current song itself.
  Song? get peekNext {
    if (_current == null) {
      if (_baseActive.isEmpty) return null;
      return _baseActive[_baseIndex < 0 ? 0 : _baseIndex];
    }
    if (_repeat == RepeatMode.one) return _current;
    if (_upNext.isNotEmpty) return _upNext.first;
    if (_baseActive.isEmpty) return null;
    if (_baseIndex < _baseActive.length - 1) return _baseActive[_baseIndex + 1];
    return _repeat == RepeatMode.all ? _baseActive.first : null;
  }

  Song? next() {
    if (_current == null) {
      // Nothing playing yet: start from base if possible
      if (_baseActive.isEmpty) return null;
      _pushHistoryNone();
      _baseIndex = (_baseIndex < 0 && _baseActive.isNotEmpty) ? 0 : _baseIndex;
      _current = _baseActive[_baseIndex];
      _currentFromUpNext = false;
      return _current;
    }

    if (_repeat == RepeatMode.one) {
      return _current; // stay on same track
    }

    // Priority: UpNext
    if (_upNext.isNotEmpty) {
      _pushHistory(_current!, _currentFromUpNext, _baseIndex);
      _current = _upNext.removeAt(0);
      _currentFromUpNext = true;
      // baseIndex does not change here
      return _current;
    }

    // Then base
    if (_baseActive.isEmpty) return null;

    final isLast = _baseIndex >= _baseActive.length - 1;

    if (!isLast) {
      _pushHistory(_current!, _currentFromUpNext, _baseIndex);
      _baseIndex += 1;
      _current = _baseActive[_baseIndex];
      _currentFromUpNext = false;
      return _current;
    }

    // End of base
    if (_repeat == RepeatMode.all) {
      _pushHistory(_current!, _currentFromUpNext, _baseIndex);
      _baseIndex = 0; // wrap O(1)
      _current = _baseActive.isNotEmpty ? _baseActive[0] : null;
      _currentFromUpNext = false;
      return _current;
    }

    // repeat=off at the end: do not advance
    return null;
  }

  /// Go back to the previous track using history stack.
  /// Returns the restored current (or null if no history).
  Song? previous() {
    if (_repeat == RepeatMode.one) {
      return _current; // stay on same track
    }
    if (_history.isEmpty) return _current;

    final h = _history.removeLast();
    _current = h.song;
    _currentFromUpNext = h.fromUpNext;
    _baseIndex = h.baseIndex;
    return _current;
  }

  // --- Helpers for history ---

  void _pushHistory(Song song, bool fromUpNext, int baseIndexSnapshot) {
    // Up Next items are a *transient* interruption queue. Once consumed they
    // must NOT be restorable via `previous()` — pressing Back should always
    // return to the last track from the normal (base) list, skipping any
    // Up Next detours (otherwise duplicates queued to Up Next reappear in
    // Now Playing when going back).
    if (fromUpNext) return;
    _history.add(_HistoryEntry(song, fromUpNext, baseIndexSnapshot));
  }

  void _pushHistoryNone() {
    // Record "no previous" as a sentinel if you want; currently unused.
  }

  /// Takes each song again from the library ([find] by YouTube id), after
  /// something there changed (its folder); the ones not in it stay.
  void refreshSongs(Song? Function(String youtubeId) find) {
    // One new song per old one: the lists share them, and Up Next's
    // entries stay distinct.
    final now = Map<Song, Song>.identity();
    Song again(Song s) =>
        now.putIfAbsent(s, () => (find(s.youtubeId) ?? s).copyWith());
    for (final list in [_baseOriginal, _baseActive, _upNext]) {
      list.setAll(0, [for (final s in list) again(s)]);
    }
    _history.setAll(0, [
      for (final h in _history)
        _HistoryEntry(again(h.song), h.fromUpNext, h.baseIndex),
    ]);
    if (_current case final s?) _current = again(s);
  }

  // --- Persistence ---

  /// Returns a serializable snapshot of the current queue state.
  QueueSnapshot snapshot() {
    const songMap = QueuePersist.songToMap;
    List<Map<String, dynamic>> songList(List<Song> songs) =>
        songs.map(songMap).toList();

    return QueueSnapshot(
      baseOriginal: songList(_baseOriginal),
      baseActive: songList(_baseActive),
      baseIndex: _baseIndex,
      upNext: songList(_upNext),
      currentSong: _current == null ? null : songMap(_current!),
      currentFromUpNext: _currentFromUpNext,
      shuffle: _shuffle,
      repeatIndex: _repeat.index,
    );
  }

  /// Restores queue state from a snapshot. Does NOT trigger playback.
  /// [find] gives the library's songs (see [QueuePersist.songFrom]).
  void restoreSnapshot(
    QueueSnapshot snap, {
    Song? Function(String youtubeId)? find,
  }) {
    Song? song(Map<String, dynamic> m) => QueuePersist.songFrom(m, find);
    List<Song> songs(Iterable<Map<String, dynamic>> list) => [
      for (final m in list) ?song(m),
    ];

    _baseOriginal
      ..clear()
      ..addAll(songs(snap.baseOriginal));
    _baseActive = songs(snap.baseActive);
    // Counting only the songs that came back.
    _baseIndex = snap.baseIndex < 0
        ? snap.baseIndex
        : (songs(snap.baseActive.take(snap.baseIndex + 1)).length - 1).clamp(
            _baseActive.isEmpty ? -1 : 0,
            _baseActive.length,
          );
    _upNext
      ..clear()
      ..addAll(songs(snap.upNext).map((s) => s.copyWith()));
    _current = switch (snap.currentSong) {
      null => null,
      final m => song(m),
    };
    _currentFromUpNext = snap.currentFromUpNext;
    _shuffle = snap.shuffle;
    _repeat = RepeatMode
        .values[snap.repeatIndex.clamp(0, RepeatMode.values.length - 1)];
    _history.clear();
  }
}

class _HistoryEntry {
  final Song song;
  final bool fromUpNext;
  final int baseIndex;

  _HistoryEntry(this.song, this.fromUpNext, this.baseIndex);
}
