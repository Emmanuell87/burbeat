// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:math';

import '../../core/models/song.dart';
import '../player/models/repeat_mode.dart';
import '../queue/state/queue_state.model.dart';
import '../settings/state/playback_settings.dart';
import 'stream_songs.dart';

/// "Keep playing" (Settings): when the last song of a list starts, songs
/// like the list's are added after it (their radios, mixed), so the music
/// doesn't stop. Not with repeat on: what repeats is the list alone. Turned
/// on during the list, what was added to it goes at once; during what was
/// added, that plays to its end first. Nor while streaming isn't allowed
/// (mobile data, with streaming off there), nor for the queue of another
/// device this one controls: that one adds its own.
class KeepPlaying {
  KeepPlaying({
    required QueueStateModel queue,
    required PlaybackSettings prefs,
    required StreamSongs streams,
    Random? random,
    this.again = const [
      Duration(seconds: 10),
      Duration(seconds: 30),
      Duration(minutes: 1),
    ],
  }) : _queue = queue,
       _prefs = prefs,
       _streams = streams,
       _random = random ?? Random() {
    _queue.addListener(_check);
  }

  /// The songs of the list whose radios are mixed: the last one, and others
  /// at random (so it sounds like the list, not only like its end).
  static const seedCount = 4;

  /// How long after a radio that brought nothing (the server or the network
  /// failed) it's asked for again, while the song is still the last one.
  final List<Duration> again;

  final QueueStateModel _queue;
  final PlaybackSettings _prefs;
  final StreamSongs _streams;
  final Random _random;

  /// The last song a radio was asked for, and in which list: once each time
  /// it's reached, not while it stays.
  ({String id, int list})? _asked;
  Timer? _retry;

  /// The songs added here to the list [_addedTo]: when they end too, more
  /// come from the list's own songs, not from songs like songs like it.
  final _added = <String>{};
  QueueSource? _addedTo;

  /// The songs heard since the list [_heardIn] started, by id: those of Up
  /// Next leave the queue once they play, and aren't to come again either.
  final _heard = <String, Song>{};
  QueueSource? _heardIn;

  /// Ends the watch (tests).
  void dispose() {
    _retry?.cancel();
    _queue.removeListener(_check);
  }

  void _check() {
    if (_queue.remote != null) return;
    if (_queue.repeatMode == RepeatMode.all) _takeBack();
    final current = _queue.current;
    if (_queue.playingFrom != _heardIn) {
      _heardIn = _queue.playingFrom;
      _heard.clear();
    }
    if (current != null) _heard[current.youtubeId] = current;
    final now = current == null
        ? null
        : (id: current.youtubeId, list: _queue.listsPlayed);
    if (_asked != now) _forget();
    if (current == null || _queue.peekNext != null) return;
    if (!_prefs.keepPlaying || !_prefs.canStream) return;
    if (_queue.repeatMode != RepeatMode.off) return;
    if (_asked != null) return;
    _asked = now;
    _ask(current, 0);
  }

  void _forget() {
    _asked = null;
    _retry?.cancel();
  }

  /// Asks for the radio of a list that ends in [current]; [tries]: how many
  /// times it brought nothing before.
  void _ask(Song current, int tries) {
    final asked = _asked;
    final from = _queue.playingFrom;
    if (from != _addedTo) {
      _addedTo = from;
      _added.clear();
    }
    final list = _queue.baseOriginal;
    final seeds = _seeds(current, list);
    if (seeds.isEmpty) return;
    unawaited(() async {
      final radio = await _streams.radioForList(
        seeds,
        list: [...list, ..._queue.upNext, ..._heard.values],
      );
      if (_asked != asked) return; // it moved on, or was asked for again
      // Not the last one now, or it repeats: asked for when it ends again.
      if (_queue.remote != null ||
          _queue.peekNext != null ||
          _queue.repeatMode != RepeatMode.off) {
        return _forget();
      }
      if (radio.isEmpty) {
        if (tries < again.length) {
          _retry = Timer(again[tries], () {
            if (_asked == asked) _ask(current, tries + 1);
          });
        }
        return;
      }
      if (_queue.appendToBase(radio, from: from)) {
        _added.addAll(radio.map((s) => s.youtubeId));
      }
    }());
  }

  /// Repeat is on: the songs added go, once the list is what plays (while
  /// they do, they are left to end). Turned off again, more are asked for at
  /// the end.
  void _takeBack() {
    if (_added.isEmpty ||
        _queue.remote != null ||
        _queue.playingFrom != _addedTo) {
      return;
    }
    // Where the base is, also during a song of Up Next.
    final base = _queue.baseActive;
    final at = _queue.baseIndex;
    if (at >= 0 && at < base.length && _added.contains(base[at].youtubeId)) {
      return;
    }
    final playing = _queue.current?.youtubeId;
    final gone = {
      for (final s in _queue.baseOriginal)
        if (s.youtubeId != playing && _added.contains(s.youtubeId)) s.youtubeId,
    };
    if (gone.isEmpty) return;
    _forget();
    _added.removeAll(gone);
    _queue.dropFromBase(gone);
  }

  /// [current] and some others of [list], the ones YouTube knows (not files
  /// added by hand).
  List<String> _seeds(Song current, List<Song> list) {
    final others = {
      for (final s in list)
        if (!s.isLocalImport && !_added.contains(s.youtubeId)) s.youtubeId,
    }..remove(current.youtubeId);
    return [
      if (!current.isLocalImport) current.youtubeId,
      ...others.toList()..shuffle(_random),
    ].take(seedCount).toList();
  }
}
