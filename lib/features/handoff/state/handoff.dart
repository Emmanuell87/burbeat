// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' hide RepeatMode;
import 'package:http/http.dart' as http;

import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../../player/models/repeat_mode.dart';
import '../../player/state/player_state.model.dart';
import '../../queue/state/queue_state.model.dart';
import '../../sync/state/library_sync.dart';

/// What another device plays (or paused not long ago), offered here.
class RemoteNow {
  RemoteNow({
    required this.device,
    required this.name,
    required this.songId,
    required this.title,
    required this.author,
    required this.position,
    required this.playing,
    DateTime? seenAt,
  }) : seenAt = seenAt ?? DateTime.now();

  factory RemoteNow.fromJson(Map j, [DateTime? seenAt]) {
    final song = j['song'] as Map;
    return RemoteNow(
      device: j['device'] as String,
      name: j['name'] as String? ?? 'Device',
      songId: song['id'] as String,
      title: song['title'] as String? ?? 'Unknown',
      author: song['author'] as String? ?? 'Unknown',
      position: Duration(milliseconds: (j['position'] as num? ?? 0).toInt()),
      playing: j['playing'] == true,
      seenAt: seenAt,
    );
  }

  /// When the PC said so.
  final DateTime seenAt;

  /// Where it is at [now]: it moves on while it plays.
  Duration positionAt(DateTime now) =>
      playing ? position + now.difference(seenAt) : position;

  final String device;
  final String name;
  final String songId;
  final String title;
  final String author;
  final Duration position;
  final bool playing;

  String get _key => '$device|$songId';
}

/// "Continue here": each device tells the PC what it plays (the song, where
/// it is, the queue), and one that isn't playing offers to continue what
/// another plays. Continuing takes its queue at the same second; the other
/// device hears it on its next report and pauses.
///
/// Only between the PC and its paired devices ([isOn]: the shared library's
/// [LibrarySync.isOn]).
class Handoff extends ChangeNotifier with WidgetsBindingObserver {
  Handoff({
    required SettingsService settings,
    required bool Function() isOn,
    Listenable? onSyncChange,
    required PlayerStateModel player,
    required QueueStateModel queue,
    required LibraryModel library,
    http.Client? client,
    this.coverFor,
    Future<void> Function()? pause,
    DateTime Function()? clock,
    Duration reportEvery = const Duration(seconds: 4),
    Duration lookEvery = const Duration(seconds: 15),
    Duration settle = const Duration(milliseconds: 600),
  }) : _settings = settings,
       _isOn = isOn,
       _syncChanges = onSyncChange,
       _player = player,
       _pause = pause ?? player.player.pause,
       _clock = clock ?? DateTime.now,
       _queue = queue,
       _library = library,
       _client = client ?? ApiClient(settings),
       _reportEvery = reportEvery,
       _lookEvery = lookEvery,
       _settle = settle;

  final SettingsService _settings;
  final bool Function() _isOn;
  final Listenable? _syncChanges;
  final Future<void> Function() _pause;
  final DateTime Function() _clock;

  /// Two places closer than this in the same song: nothing to continue.
  static const sameSpot = Duration(seconds: 15);

  /// The song this device just handed over: not offered back here (the
  /// other device plays it now) until this one plays again.
  String? _handedOver;
  final PlayerStateModel _player;
  final QueueStateModel _queue;
  final LibraryModel _library;
  final http.Client _client;
  final Duration _reportEvery;
  final Duration _lookEvery;
  final Duration _settle;

  /// A cover for a song not in the library (a saved file), or null.
  final Future<String?> Function(String youtubeId)? coverFor;

  RemoteNow? _offer;
  final _dismissed = <String>{};
  final _continued = StreamController<String>.broadcast();
  Timer? _reportTimer;
  Timer? _lookTimer;
  Timer? _soon;
  String? _lastSignature;
  String? _lastQueue;
  bool _started = false;
  bool _continuing = false;

  /// The PC's server: what the devices play goes through it ([_isOn]: there
  /// is one).
  String get _api => _settings.pcUrl ?? '';

  /// What another device plays, to continue here. Null when this device
  /// plays, when it has the same song at about the same second (nothing to
  /// continue), or for the song it just handed over.
  RemoteNow? get offer {
    final o = _offer;
    // Controlling another device: its music is already this one's.
    if (o == null || _player.isPlaying || _player.remote != null) return null;
    if (o.songId == _handedOver) return null;
    if (o.songId == _player.id) {
      final gap = o.positionAt(_clock()) - _player.position;
      if (gap.abs() < sameSpot) return null;
    }
    return o;
  }

  /// Whether "Continue here" is on its way.
  bool get isContinuing => _continuing;

  /// The name of a device that continued what this one played (this one
  /// has just paused).
  Stream<String> get continuedElsewhere => _continued.stream;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _player.addListener(_playerChanged);
    _queue.addListener(_queueChanged);
    _syncChanges?.addListener(_syncChanged);
    rest(false);
    unawaited(look());
  }

  /// Nobody looks and nothing plays (AppRest): it stops telling and looking
  /// by itself. What changes here is still told.
  void rest(bool resting) {
    _reportTimer?.cancel();
    _lookTimer?.cancel();
    if (resting || !_started) return;
    _reportTimer = Timer.periodic(_reportEvery, (_) {
      if (_player.isPlaying) _report();
    });
    _lookTimer = Timer.periodic(_lookEvery, (_) => look());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player.removeListener(_playerChanged);
    _queue.removeListener(_queueChanged);
    _syncChanges?.removeListener(_syncChanged);
    _reportTimer?.cancel();
    _lookTimer?.cancel();
    _soon?.cancel();
    _continued.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(look());
  }

  bool _wasOn = false;

  void _syncChanged() {
    if (_isOn() && !_wasOn) unawaited(look());
    _wasOn = _isOn();
  }

  /// Song, play/pause and (while paused) the second: a change is reported
  /// soon; while playing it's also reported every few seconds.
  void _playerChanged() {
    final paused = _player.isPlaying ? '' : '${_player.position.inSeconds}';
    final signature = '${_player.id}|${_player.isPlaying}|$paused';
    if (signature == _lastSignature) return;
    final wasPlaying = _lastSignature?.split('|')[1] == 'true';
    _lastSignature = signature;
    // Playing here again: what was handed over may be offered again later.
    if (_player.isPlaying) _handedOver = null;
    _soon?.cancel();
    _soon = Timer(_settle, _report);
    // Paused here: the offers matter again.
    if (wasPlaying && !_player.isPlaying) unawaited(look());
    notifyListeners();
  }

  /// What follows changed with the same song on (a radio that came, a drag):
  /// told soon too, or a device controlling this one would show the queue
  /// from before until the song changes.
  void _queueChanged() {
    if (_player.remote != null) return;
    final now = [
      for (final s in _queue.baseActive) s.youtubeId,
      '|${_queue.baseIndex}|',
      for (final s in _queue.upNext) s.youtubeId,
      '|${_queue.repeatMode.name}|${_queue.shuffleEnabled}',
    ].join(',');
    if (now == _lastQueue) return;
    _lastQueue = now;
    _soon?.cancel();
    _soon = Timer(_settle, _report);
  }

  static Map<String, Object?> songJson(Song s) => {
    'id': s.youtubeId,
    'title': s.title,
    'author': s.author,
    'duration': s.duration,
    if (s.thumbnailUrl case final t? when t.startsWith('https://'))
      'thumbnail': t,
  };

  /// Whether [s] can play on another device (not a file imported here).
  static bool shared(Song s) => !s.isLocalImport;

  /// This device's state for the PC (its song null: nothing to offer).
  @visibleForTesting
  Map<String, Object?> state() {
    final cur = _queue.current;
    if (_player.remote != null ||
        cur == null ||
        !shared(cur) ||
        _player.id != cur.youtubeId) {
      return {'song': null};
    }
    final (:order, :index) = _order(cur);
    final queue = <Song>[];
    var sharedIndex = 0;
    for (var i = 0; i < order.length; i++) {
      if (i == index) sharedIndex = queue.length;
      if (shared(order[i])) queue.add(order[i]);
    }
    final from = _queue.playingFrom;
    return {
      'song': songJson(cur),
      'position': _player.position.inMilliseconds,
      'playing': _player.isPlaying,
      'queue': [for (final s in queue) songJson(s)],
      'index': sharedIndex,
      'up_next': [
        for (final s in _queue.upNext)
          if (shared(s)) songJson(s),
      ],
      'repeat': _queue.repeatMode.name,
      'shuffle': _queue.shuffleEnabled,
      'duration': _player.duration.inMilliseconds,
      if (PlayerStateModel.hasVolumeControl) 'volume': _player.volume,
      if (from != null) ...{'from': from.name, 'from_kind': from.kind},
    };
  }

  /// The queue as it plays, with the song playing at [index]: the base, or
  /// with a song from Up Next after where the base was.
  ({List<Song> order, int index}) _order(Song cur) {
    final base = _queue.baseActive;
    final at = _queue.baseIndex;
    if (at >= 0 && at < base.length && base[at].youtubeId == cur.youtubeId) {
      return (order: base, index: at);
    }
    final cut = (at + 1).clamp(0, base.length);
    return (
      order: [...base.sublist(0, cut), cur, ...base.sublist(cut)],
      index: cut,
    );
  }

  /// [index], or the nearest row whose song is [id] if the queue changed
  /// meanwhile (null: none is).
  static int? _rowOf(List<Song> rows, int index, String? id) {
    if (id == null) return index >= 0 && index < rows.length ? index : null;
    int? best;
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].youtubeId != id) continue;
      if (best == null || (i - index).abs() < (best - index).abs()) best = i;
    }
    return best;
  }

  /// A tap, on another device, on the song [id] at [index] of this one's
  /// queue as [state] gave it (only songs that can be shared).
  void jumpTo(int index, {String? id}) {
    final cur = _queue.current;
    if (cur == null) return;
    final base = _queue.baseActive;
    final (:order, index: playing) = _order(cur);
    final orderShared = [
      for (var i = 0; i < order.length; i++)
        if (shared(order[i])) i,
    ];
    final row = _rowOf([for (final i in orderShared) order[i]], index, id);
    if (row == null) return;
    final at = orderShared[row];
    if (at == playing) return;
    // [order] is the base with the song playing from Up Next put in: past
    // it, the base's own index is one less.
    final inBase = order.length == base.length || at < playing ? at : at - 1;
    _queue.playAt(inBase, tapped: false);
  }

  /// A tap, on another device, on Up Next's song [id] at [index] (as
  /// [state] gave it).
  void jumpToUpNext(int index, {String? id}) {
    final up = _queue.upNext;
    final mine = [
      for (var i = 0; i < up.length; i++)
        if (shared(up[i])) i,
    ];
    final row = _rowOf([for (final i in mine) up[i]], index, id);
    if (row != null) _queue.playNowFromUpNext(mine[row], tapped: false);
  }

  /// Where the song at [index] of this one's queue as [state] gave it is
  /// in the base, if it is [id] and comes after the one playing (the rows
  /// another device can drag or take off). Null otherwise.
  int? _inBase(int index, String id) {
    final cur = _queue.current;
    if (cur == null) return null;
    final base = _queue.baseActive;
    final (:order, index: playing) = _order(cur);
    final orderShared = [
      for (var i = 0; i < order.length; i++)
        if (shared(order[i])) i,
    ];
    if (index < 0 || index >= orderShared.length) return null;
    final at = orderShared[index];
    if (at <= playing || order[at].youtubeId != id) return null;
    // Past the song playing from Up Next (put in [order]), the base's own
    // index is one less.
    return order.length == base.length ? at : at - 1;
  }

  /// Where Up Next's song at [index] as [state] gave it is, if it is [id].
  int? _inUpNext(int index, String id) {
    final up = _queue.upNext;
    final mine = [
      for (var i = 0; i < up.length; i++)
        if (shared(up[i])) i,
    ];
    if (index < 0 || index >= mine.length) return null;
    final at = mine[index];
    return up[at].youtubeId == id ? at : null;
  }

  /// Another device dragged a row of this one's queue (indexes as [state]
  /// gave them): it moves here. Nothing moves if the song there isn't
  /// [id] any more.
  void moveIn({
    required bool upNext,
    required int from,
    required int to,
    required String id,
  }) {
    if (upNext) {
      final a = _inUpNext(from, id);
      if (a == null) return;
      final up = _queue.upNext;
      final mine = [
        for (var i = 0; i < up.length; i++)
          if (shared(up[i])) i,
      ];
      final b = mine.isEmpty ? a : mine[to.clamp(0, mine.length - 1)];
      _queue.moveUpNext(a, b);
      return;
    }
    final a = _inBase(from, id);
    if (a == null) return;
    // Where it lands: the place of the song now at [to] (after the one
    // playing; the last row if past the end).
    final base = _queue.baseActive;
    final first = _queue.baseIndex + 1;
    final cur = _queue.current;
    final order = cur == null ? base : _order(cur).order;
    final orderShared = [
      for (var i = 0; i < order.length; i++)
        if (shared(order[i])) i,
    ];
    int b;
    if (to >= orderShared.length) {
      b = base.length - 1;
    } else {
      final at = orderShared[to.clamp(0, orderShared.length - 1)];
      b = order.length == base.length ? at : at - 1;
    }
    _queue.moveBase(a, b.clamp(first, base.length - 1));
  }

  /// Another device took a row of this one's queue off (as in [moveIn]).
  void dropFrom({
    required bool upNext,
    required int index,
    required String id,
  }) {
    if (upNext) {
      final at = _inUpNext(index, id);
      if (at != null) _queue.removeUpNextAt(at);
      return;
    }
    final at = _inBase(index, id);
    if (at != null) _queue.removeBaseAt(at);
  }

  /// Tells the PC what plays here now.
  @visibleForTesting
  Future<void> reportNow() => _report();

  Future<void> _report() async {
    if (!_isOn()) return;
    try {
      final r = await _client
          .put(
            Uri.parse('$_api/now'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode(state()),
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final by = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['taken_by'];
      if (by is String && _player.isPlaying) {
        logI('[Handoff] continued on $by: pausing here');
        final song = _player.id;
        await _pause();
        _handedOver = song;
        _continued.add(by);
      }
    } catch (e) {
      logW('[Handoff] report: $e');
    }
  }

  /// Asks the PC what the other devices play.
  Future<void> look() async {
    if (!_isOn()) {
      if (_offer != null) {
        _offer = null;
        notifyListeners();
      }
      return;
    }
    RemoteNow? found;
    try {
      final r = await _client
          .get(Uri.parse('$_api/now'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final now = _clock();
      for (final j in jsonDecode(utf8.decode(r.bodyBytes)) as List) {
        final o = RemoteNow.fromJson(j as Map, now);
        if (!_dismissed.contains(o._key)) {
          found = o;
          break;
        }
      }
    } catch (e) {
      logW('[Handoff] look: $e');
      return;
    }
    final changed =
        found?._key != _offer?._key ||
        found?.position != _offer?.position ||
        found?.playing != _offer?.playing;
    _offer = found;
    if (changed) notifyListeners();
  }

  /// "×": not offered again until it plays another song.
  void dismiss() {
    final o = _offer;
    if (o == null) return;
    _dismissed.add(o._key);
    _offer = null;
    notifyListeners();
  }

  /// "Continue here": takes the other device's queue at the same second.
  /// Null when it worked, else why not (for the user).
  Future<String?> continueHere() async {
    final o = _offer;
    if (o == null || _continuing) return null;
    _continuing = true;
    notifyListeners();
    try {
      final r = await _client
          .post(Uri.parse('$_api/now/${Uri.encodeComponent(o.device)}/take'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 404) {
        _offer = null;
        return tr.stoppedPlaying(o.name);
      }
      if (r.statusCode != 200) return tr.couldntReachPc;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final songs = await songsFrom(j['queue'] as List? ?? const []);
      if (songs.isEmpty) return tr.nothingToContinue;
      final upNext = await songsFrom(j['up_next'] as List? ?? const []);
      final repeat = RepeatMode.values
          .where((m) => m.name == j['repeat'])
          .firstOrNull;
      final from = j['from'], kind = j['from_kind'];
      _offer = null;
      await _queue.continueFrom(
        songs: songs,
        index: (j['index'] as num? ?? 0).toInt(),
        position: Duration(milliseconds: (j['position'] as num? ?? 0).toInt()),
        upNext: upNext,
        repeat: repeat,
        from: from is String && kind is String
            ? (kind: kind, name: from)
            : null,
      );
      return null;
    } catch (e) {
      logW('[Handoff] continue: $e');
      return tr.couldntContinue;
    } finally {
      _continuing = false;
      notifyListeners();
    }
  }

  /// The songs to queue: the library's own when it has them (their files,
  /// their covers), the rest streamed, with covers fetched for a short
  /// while (they're kept on disk, so it's quick the next time).
  Future<List<Song>> songsFrom(List raw) async {
    final mine = {for (final s in _library.songs) s.youtubeId: s};
    final covers = <String, String?>{};
    final get = coverFor;
    if (get != null) {
      final missing = [
        for (final j in raw)
          if (j is Map && j['id'] is String && !mine.containsKey(j['id']))
            j['id'] as String,
      ].take(30).toList();
      await Future.wait([
        for (final id in missing)
          get(id)
              .timeout(const Duration(seconds: 4), onTimeout: () => null)
              .then((c) => covers[id] = c, onError: (_) => null),
      ]);
    }
    return [
      for (final j in raw)
        if (j is Map && j['id'] is String)
          mine[j['id']] ??
              Song.stream(
                youtubeId: j['id'] as String,
                title: j['title'] as String? ?? 'Unknown',
                author: j['author'] as String? ?? 'Unknown',
                duration: (j['duration'] as num? ?? 0).toInt(),
                thumbnailUrl: covers[j['id']],
              ),
    ];
  }
}
