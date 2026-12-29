// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import '../../../core/utils/logging.dart';
import '../../player/state/player_state.model.dart';
import '../../queue/state/queue_state.model.dart';
import '../data/play_log.dart';

/// Writes down what plays here (the metrics): how long each song was
/// listened to, by the clock while it plays (a seek doesn't count, a
/// pause stops it).
///
/// A play counts once half the song, or 4 minutes, was listened to
/// (Last.fm's rule, see [countsAfter]); shorter ones (skipped) aren't kept.
/// Songs of 30 s or less never count. Its row is written once it counts and kept up to date
/// every [saveEvery], so closing the app mid-song loses little. While this
/// device controls another, nothing plays here: the other one writes it
/// down.
class PlayTracker {
  PlayTracker({
    required PlayerStateModel player,
    required QueueStateModel queue,
    required PlayLog log,
    Stream<bool>? completed,
    DateTime Function()? clock,
    this.unknownLength = const Duration(seconds: 30),
    this.saveEvery = const Duration(seconds: 10),
    this.onCounted,
  }) : _player = player,
       _queue = queue,
       _log = log,
       _clock = clock ?? DateTime.now {
    _player.addListener(_onPlayer);
    // A song that ends and starts again (repeat one) is another play.
    _completedSub = completed?.listen((done) {
      if (done) _restart();
    });
    _onPlayer();
  }

  final PlayerStateModel _player;
  final QueueStateModel _queue;
  final PlayLog _log;
  final DateTime Function() _clock;

  /// From how long a play counts when the song's length isn't known.
  final Duration unknownLength;

  /// From how long a play of a song [length] long counts: half of it, at
  /// most 4 minutes; null if it never does (30 s or less). [unknown] when
  /// the length isn't known.
  static Duration? countsAfter(Duration length, {required Duration unknown}) {
    if (length <= Duration.zero) return unknown;
    if (length <= const Duration(seconds: 30)) return null;
    final half = length ~/ 2;
    const most = Duration(minutes: 4);
    return half < most ? half : most;
  }

  final Duration saveEvery;

  /// A play just counted (the lists that show them may change).
  final void Function()? onCounted;

  StreamSubscription<bool>? _completedSub;
  Timer? _timer;
  _Play? _play;

  /// Writes, one after another.
  Future<void> _writes = Future.value();

  void _onPlayer() {
    final here = _player.remote == null;
    final id = here ? _player.id : null;
    if (id != _play?.youtubeId) {
      _finish();
      if (id != null) _start(id);
    }
    final p = _play;
    if (p == null) return;
    // The names may come a moment after the song.
    p.title = _player.title ?? p.title;
    p.author = _player.author ?? p.author;
    p.thumbnail = _player.backgroundUrl ?? p.thumbnail;
    // Kept while it plays: when it's saved, another song may be loaded.
    if (_player.duration > Duration.zero) p.length = _player.duration;
    final playing = here && _player.isPlaying;
    final now = _clock();
    if (playing && p.since == null) {
      p.since = now;
      _timer ??= Timer.periodic(saveEvery, (_) => _save());
    } else if (!playing && p.since != null) {
      p.listened += now.difference(p.since!);
      p.since = null;
      _save();
    }
  }

  void _start(String id) {
    final from = _queue.playingFrom;
    _play = _Play(
      youtubeId: id,
      title: _player.title ?? '',
      author: _player.author ?? '',
      thumbnail: _player.backgroundUrl,
      startedAt: _clock(),
      fromKind: from?.kind,
      fromName: from?.name,
    );
  }

  /// The song ended: its play is done; if it starts again, that's another.
  void _restart() {
    final id = _play?.youtubeId;
    if (id == null) return;
    _finish();
    _start(id);
    _onPlayer();
  }

  void _finish() {
    final p = _play;
    if (p == null) return;
    if (p.since != null) {
      p.listened += _clock().difference(p.since!);
      p.since = null;
    }
    _save(p);
    _play = null;
    _timer?.cancel();
    _timer = null;
  }

  /// Writes [p] (the one playing if null) down, if it counts by now.
  void _save([_Play? p]) {
    p ??= _play;
    if (p == null) return;
    var listened = p.listened;
    if (p.since != null) listened += _clock().difference(p.since!);
    final length = _player.id == p.youtubeId ? _player.duration : null;
    if (length != null) p.length = length;
    final needed = countsAfter(p.length, unknown: unknownLength);
    if (needed == null || listened < needed) return;
    final play = p;
    _writes = _writes.then((_) async {
      try {
        final row = play.row;
        if (row == null) {
          play.row = await _log.add(
            PlayRecord(
              youtubeId: play.youtubeId,
              title: play.title.isEmpty ? 'Unknown' : play.title,
              author: play.author.isEmpty ? 'Unknown' : play.author,
              thumbnail: play.thumbnail,
              startedAt: play.startedAt,
              listened: listened,
              duration: _player.id == play.youtubeId
                  ? _player.duration
                  : Duration.zero,
              fromKind: play.fromKind,
              fromName: play.fromName,
            ),
          );
          onCounted?.call();
        } else if (listened > play.saved) {
          await _log.setListened(row, listened);
        }
        if (listened > play.saved) play.saved = listened;
      } catch (e) {
        logW('[Plays] not saved: $e');
      }
    });
  }

  /// Waits for what is being written (tests).
  Future<void> get settled => _writes;

  void dispose() {
    _finish();
    _player.removeListener(_onPlayer);
    _completedSub?.cancel();
  }
}

class _Play {
  _Play({
    required this.youtubeId,
    required this.title,
    required this.author,
    required this.thumbnail,
    required this.startedAt,
    required this.fromKind,
    required this.fromName,
  });

  final String youtubeId;
  String title;
  String author;
  String? thumbnail;
  final DateTime startedAt;
  final String? fromKind;
  final String? fromName;

  Duration listened = Duration.zero;

  /// The song's length, once known (zero until then).
  Duration length = Duration.zero;

  /// Playing since then (null: paused).
  DateTime? since;

  /// Its row, once it counts; and the time last written there.
  int? row;
  Duration saved = Duration.zero;
}
