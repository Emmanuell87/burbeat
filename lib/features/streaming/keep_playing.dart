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
/// (mobile data, with streaming off there).
class KeepPlaying {
  KeepPlaying({
    required QueueStateModel queue,
    required PlaybackSettings prefs,
    required StreamSongs streams,
    Random? random,
  }) : _queue = queue,
       _prefs = prefs,
       _streams = streams,
       _random = random ?? Random() {
    _queue.addListener(_check);
  }

  /// The songs of the list whose radios are mixed: the last one, and others
  /// at random (so it sounds like the list, not only like its end).
  static const seedCount = 4;

  final QueueStateModel _queue;
  final PlaybackSettings _prefs;
  final StreamSongs _streams;
  final Random _random;

  /// The last song a radio was asked for (once per song reaching the end).
  String? _askedFor;

  /// The songs added here to the list [_addedTo]: when they end too, more
  /// come from the list's own songs, not from songs like songs like it.
  final _added = <String>{};
  QueueSource? _addedTo;

  /// The songs heard since the list [_heardIn] started, by id: those of Up
  /// Next leave the queue once they play, and aren't to come again either.
  final _heard = <String, Song>{};
  QueueSource? _heardIn;

  /// Ends the watch (tests).
  void dispose() => _queue.removeListener(_check);

  void _check() {
    if (_queue.repeatMode == RepeatMode.all) _takeBack();
    final current = _queue.current;
    if (_queue.playingFrom != _heardIn) {
      _heardIn = _queue.playingFrom;
      _heard.clear();
    }
    if (current != null) _heard[current.youtubeId] = current;
    if (current == null || _queue.peekNext != null) return;
    if (!_prefs.keepPlaying || !_prefs.canStream) return;
    if (_queue.repeatMode != RepeatMode.off) return;
    if (_askedFor == current.youtubeId) return;
    _askedFor = current.youtubeId;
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
      // Still the last one, of the same list.
      if (_queue.current?.youtubeId != current.youtubeId ||
          _queue.peekNext != null ||
          _queue.repeatMode != RepeatMode.off) {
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
    _askedFor = null;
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
