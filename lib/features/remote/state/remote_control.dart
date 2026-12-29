// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/logging.dart';
import '../../handoff/state/handoff.dart';
import '../../player/models/repeat_mode.dart';
import '../../player/state/player_state.model.dart';
import '../../queue/state/queue_state.model.dart';
import 'remote_target.dart';

/// A device music can play on, as the PC lists it.
class RemoteDevice {
  const RemoteDevice({
    required this.id,
    required this.name,
    required this.isPc,
    required this.isMe,
    required this.playing,
    this.songTitle,
  });

  factory RemoteDevice.fromJson(Map j) => RemoteDevice(
    id: j['id'] as String,
    name: j['name'] as String? ?? 'Device',
    isPc: j['kind'] == 'pc',
    isMe: j['me'] == true,
    playing: j['playing'] == true,
    songTitle: (j['song'] as Map?)?['title'] as String?,
  );

  final String id;
  final String name;
  final bool isPc;

  /// This device.
  final bool isMe;
  final bool playing;

  /// What it has (playing or paused), if anything.
  final String? songTitle;
}

/// Remote control, like Spotify Connect, between the PC and its paired
/// devices (only while the shared library is on: [isOn]).
///
/// Each device waits for orders from the others and does them here. And
/// one can play on another ([playOn]): the music moves there if only this
/// one played, and this one becomes its remote. Then the player shows what
/// plays there, and what the user does (play, skip, seek, a song picked
/// from a list) is sent there ([RemoteTarget], through the player and the
/// queue). Picking this device again brings the music back ([bringHere]).
class RemoteControl extends ChangeNotifier implements RemoteTarget {
  RemoteControl({
    required SettingsService settings,
    required bool Function() isOn,
    required PlayerStateModel player,
    required QueueStateModel queue,
    required Handoff handoff,
    Future<void> Function()? awake,
    http.Client? client,
    Duration retryAfter = const Duration(seconds: 5),
    Duration settle = const Duration(milliseconds: 700),
    Duration debounce = const Duration(milliseconds: 150),
  }) : _settings = settings,
       _isOn = isOn,
       _player = player,
       _queue = queue,
       _handoff = handoff,
       _awake = awake ?? Future<void>.value,
       _client = client ?? ApiClient(settings),
       _retryAfter = retryAfter,
       _settle = settle,
       _debounce = debounce;

  final SettingsService _settings;
  final bool Function() _isOn;
  final PlayerStateModel _player;
  final QueueStateModel _queue;
  final Handoff _handoff;

  /// Done while the app doesn't rest (AppRest): resting, it waits for
  /// nothing from the PC.
  final Future<void> Function() _awake;
  final http.Client _client;
  final Duration _retryAfter;
  final Duration _settle;
  final Duration _debounce;

  /// How long the PC holds a wait (orders, a device's state) at most.
  static const _wait = 20;
  static const _waitLimit = Duration(seconds: _wait + 10);
  static const _quick = Duration(seconds: 8);

  /// The PC's server: what the devices play goes through it ([_isOn]: there
  /// is one).
  String get _api => _settings.pcUrl ?? '';

  bool _started = false;
  bool _disposed = false;
  final _notices = StreamController<String>.broadcast();

  /// Something to tell the user (the device controlled closed, and so on).
  Stream<String> get notices => _notices.stream;

  // ----- Controlling another device -----

  RemoteDevice? _target;

  /// The device this one controls, or null when it plays here.
  RemoteDevice? get target => _target;
  bool get isControlling => _target != null;

  /// What the device controlled said last ([Handoff.state]'s shape).
  Map? _last;
  int _version = -1;
  String? _lastQueueKey;
  bool _busy = false;

  /// Whether [playOn] or [bringHere] is on its way.
  bool get isBusy => _busy;

  /// The devices to play on, this one first; empty if the PC can't say.
  Future<List<RemoteDevice>> devices() async {
    if (!_isOn()) return const [];
    try {
      final r = await _client
          .get(Uri.parse('$_api/remote/devices'))
          .timeout(_quick);
      if (r.statusCode != 200) return const [];
      return [
        for (final j in jsonDecode(utf8.decode(r.bodyBytes)) as List)
          RemoteDevice.fromJson(j as Map),
      ];
    } catch (e) {
      logW('[Remote] devices: $e');
      return const [];
    }
  }

  /// Plays on [device]: this one again ([bringHere]), or another. If only
  /// here (or on the device controlled) something plays, it moves there;
  /// if [device] plays already, this one just controls it. Null when it
  /// worked, else why not (for the user).
  Future<String?> playOn(RemoteDevice device) async {
    if (device.isMe) return isControlling ? bringHere() : null;
    if (device.id == _target?.id || _busy) return null;
    _busy = true;
    notifyListeners();
    try {
      Map? moving;
      final from = _target;
      if (!device.playing) {
        if (from != null) {
          final last = _last;
          if (last != null && last['song'] != null) {
            moving = {...last, 'position': _player.position.inMilliseconds};
          }
        } else {
          final here = _handoff.state();
          if (here['song'] != null) moving = here;
        }
      }
      if (moving != null) {
        final why = await _order(device, {'cmd': 'take_over', 'state': moving});
        if (why != null) return why;
        if (from != null) unawaited(_order(from, {'cmd': 'pause'}));
      }
      _control(device, moving);
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _control(RemoteDevice device, Map? state) {
    _target = device;
    _version = -1;
    _lastQueueKey = null;
    _queue.stopMirroring();
    _player.controlRemotely(this);
    if (state != null) unawaited(_show(state));
    unawaited(_handoff.reportNow()); // nothing plays here now
    notifyListeners();
    unawaited(_follow(device)); // one that followed another stops
  }

  /// Follows what plays on [device] while this one controls it.
  Future<void> _follow(RemoteDevice device) async {
    while (!_disposed && _target?.id == device.id) {
      await _awake();
      if (_disposed || _target?.id != device.id) return;
      try {
        final r = await _client
            .get(
              Uri.parse(
                '$_api/now/${Uri.encodeComponent(device.id)}'
                '?after=$_version&wait=$_wait',
              ),
            )
            .timeout(_waitLimit);
        if (_target?.id != device.id) return;
        if (r.statusCode != 200) {
          await Future.delayed(_retryAfter);
          continue;
        }
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        _version = (j['v'] as num? ?? -1).toInt();
        if (j['open'] != true) {
          _leave(why: tr.closedPlayingHere(device.name));
          return;
        }
        final state = j['state'];
        if (state is Map) await _show(state);
      } catch (e) {
        logW('[Remote] follow ${device.name}: $e');
        if (_target?.id != device.id) return;
        await Future.delayed(_retryAfter);
      }
    }
  }

  /// Shows [state] (what plays on the device controlled) in the player
  /// and the queue.
  Future<void> _show(Map state) async {
    if (_target == null) return;
    final song = state['song'];
    if (song is! Map || song['id'] is! String) return;
    _last = state;
    final queue = state['queue'] as List? ?? const [];
    final upNext = state['up_next'] as List? ?? const [];
    final key = [
      for (final s in queue) (s as Map)['id'],
      '|',
      for (final s in upNext) (s as Map)['id'],
      '|${state['index']}|${state['repeat']}|${state['shuffle']}',
    ].join(',');
    if (key != _lastQueueKey) {
      _lastQueueKey = key;
      final songs = await _handoff.songsFrom(queue);
      final next = await _handoff.songsFrom(upNext);
      if (_target == null) return;
      final from = state['from'], kind = state['from_kind'];
      _queue.mirror(
        songs: songs,
        index: (state['index'] as num? ?? 0).toInt(),
        upNext: next,
        repeat: RepeatMode.values
            .where((m) => m.name == state['repeat'])
            .firstOrNull,
        shuffle: state['shuffle'] == true,
        from: from is String && kind is String
            ? (kind: kind, name: from)
            : null,
      );
    }
    final id = song['id'] as String;
    if (_queue.isAheadOf(id)) return; // said before the tap here got there
    final mine = _queue.current?.youtubeId == id ? _queue.current : null;
    final volume = state['volume'];
    _player.showRemote(
      trackId: id,
      title: song['title'] as String? ?? 'Unknown',
      author: song['author'] as String? ?? 'Unknown',
      // Drawn from a file: this device's copy of the cover, if any.
      background: mine?.thumbnailUrl,
      playing: state['playing'] == true,
      position: Duration(
        milliseconds: (state['position'] as num? ?? 0).toInt(),
      ),
      duration: Duration(
        milliseconds:
            (state['duration'] as num? ??
                    ((song['duration'] as num? ?? 0) * 1000))
                .toInt(),
      ),
      volume: volume is num ? volume.toDouble() : null,
    );
  }

  /// Stops controlling: plays here again, with the song that showed paused
  /// where it was ([reopen]), and tells the user [why].
  void _leave({String? why, bool reopen = true}) {
    if (_target == null) return;
    _target = null;
    _last = null;
    _cancelPending();
    final cur = _queue.current;
    final at = _player.position;
    _player.stopControlling();
    _queue.stopMirroring();
    if (reopen && cur != null) {
      unawaited(
        _player.openTrackAt(
          trackId: cur.youtubeId,
          filePath: _queue.mediaFor(cur),
          background: cur.thumbnailUrl,
          title: cur.title,
          author: cur.author,
          at: at,
          play: false,
        ),
      );
    }
    if (why != null) _notices.add(why);
    notifyListeners();
  }

  /// Brings the music back here from the device controlled, at the same
  /// second (playing if it played). Null when it worked, else why not.
  Future<String?> bringHere() async {
    final device = _target;
    if (device == null || _busy) return null;
    _busy = true;
    notifyListeners();
    try {
      final r = await _client
          .post(Uri.parse('$_api/now/${Uri.encodeComponent(device.id)}/take'))
          .timeout(_quick);
      if (r.statusCode == 404) {
        _leave(); // nothing plays there: what showed stays, paused
        return null;
      }
      if (r.statusCode != 200) return tr.couldntReachPc;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      // It would pause on its next report; now is better.
      unawaited(_order(device, {'cmd': 'pause'}));
      _leave(reopen: false);
      await _continue(j);
      return null;
    } catch (e) {
      logW('[Remote] bring here: $e');
      return tr.couldntBringHere;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _continue(Map state, {bool? play}) async {
    final songs = await _handoff.songsFrom(state['queue'] as List? ?? const []);
    if (songs.isEmpty) return;
    final upNext = await _handoff.songsFrom(
      state['up_next'] as List? ?? const [],
    );
    final from = state['from'], kind = state['from_kind'];
    await _queue.continueFrom(
      songs: songs,
      index: (state['index'] as num? ?? 0).toInt(),
      position: Duration(
        milliseconds: (state['position'] as num? ?? 0).toInt(),
      ),
      upNext: upNext,
      repeat: RepeatMode.values
          .where((m) => m.name == state['repeat'])
          .firstOrNull,
      from: from is String && kind is String ? (kind: kind, name: from) : null,
      play: play ?? state['playing'] == true,
    );
  }

  /// Sends [order] to [device]. Null when it got there, else why not.
  Future<String?> _order(
    RemoteDevice device,
    Map<String, Object?> order,
  ) async {
    try {
      final r = await _client
          .post(
            Uri.parse('$_api/remote/${Uri.encodeComponent(device.id)}'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode(order),
          )
          .timeout(_quick);
      if (r.statusCode == 200) return null;
      if (r.statusCode == 404) return tr.isntOpen(device.name);
      return tr.couldntReach(device.name);
    } catch (e) {
      logW('[Remote] order ${order['cmd']}: $e');
      return tr.couldntReachPc;
    }
  }

  /// An order to the device controlled; if it went away, this one plays
  /// again.
  void _send(Map<String, Object?> order) {
    final device = _target;
    if (device == null) return;
    unawaited(
      _order(device, order).then((why) {
        if (why == null || _target?.id != device.id) return;
        if (why == tr.isntOpen(device.name)) {
          _leave(why: tr.closedPlayingHere(device.name));
        } else {
          _notices.add(why);
        }
      }),
    );
  }

  final _pending = <String, Timer>{};

  /// Only the last of a quick run (a drag) is sent.
  void _sendSoon(String cmd, Map<String, Object?> order) {
    _pending[cmd]?.cancel();
    _pending[cmd] = Timer(_debounce, () {
      _pending.remove(cmd);
      _send(order);
    });
  }

  Timer? _again;

  /// The queue shown changed here before the device controlled says so. If
  /// it doesn't do it (the order was lost, or refused there), what it last
  /// said shows again.
  void _changedHere() {
    _lastQueueKey = null;
    _again?.cancel();
    _again = Timer(
      QueueStateModel.editWindow + const Duration(milliseconds: 200),
      () {
        final last = _last;
        if (last == null || _target == null) return;
        final id = (last['song'] as Map?)?['id'];
        if (_player.id != id || _queue.current?.youtubeId != id) {
          unawaited(_show(last));
        }
      },
    );
  }

  void _cancelPending() {
    _again?.cancel();
    for (final t in _pending.values) {
      t.cancel();
    }
    _pending.clear();
  }

  // ----- RemoteTarget: what the player and the queue send -----

  @override
  void play() => _send({'cmd': 'play'});

  @override
  void pause() => _send({'cmd': 'pause'});

  @override
  void seek(Duration to) =>
      _sendSoon('seek', {'cmd': 'seek', 'ms': to.inMilliseconds});

  @override
  bool get hasVolume => _last?['volume'] is num;

  @override
  void setVolume(double value) =>
      _sendSoon('volume', {'cmd': 'volume', 'value': value});

  @override
  void next() => _send({'cmd': 'next'});

  @override
  void previous() => _send({'cmd': 'previous'});

  @override
  void setShuffle(bool on) => _send({'cmd': 'shuffle', 'on': on});

  @override
  void setRepeat(RepeatMode mode) =>
      _send({'cmd': 'repeat', 'mode': mode.name});

  @override
  void jump(int index, String id) {
    _changedHere();
    _send({'cmd': 'jump', 'index': index, 'id': id});
  }

  @override
  void jumpUpNext(int index, String id) {
    _changedHere();
    _send({'cmd': 'jump_up_next', 'index': index, 'id': id});
  }

  @override
  void load(
    List<Song> songs, {
    int index = 0,
    bool shuffled = false,
    QueueSource? from,
  }) {
    if (songs.isEmpty) return;
    final picked = songs[index.clamp(0, songs.length - 1)];
    if (!shuffled && !Handoff.shared(picked)) {
      _notices.add(tr.songOnlyHere);
      return;
    }
    final shared = <Song>[];
    var at = 0;
    for (var i = 0; i < songs.length; i++) {
      if (i == index) at = shared.length;
      if (Handoff.shared(songs[i])) shared.add(songs[i]);
    }
    if (shared.isEmpty) {
      _notices.add(tr.songsOnlyHere);
      return;
    }
    _send({
      'cmd': 'load',
      'songs': [for (final s in shared) Handoff.songJson(s)],
      'index': at,
      'shuffled': shuffled,
      if (from != null) ...{'from': from.name, 'from_kind': from.kind},
    });
  }

  @override
  void addUpNext(Song song) => _sendSong('add_up_next', song);

  @override
  void clearUpNext() {
    _changedHere();
    _send({'cmd': 'clear_up_next'});
  }

  @override
  void playNext(Song song) => _sendSong('play_next', song);

  @override
  void remove(Song song) {
    if (Handoff.shared(song)) {
      _send({'cmd': 'remove', 'song': Handoff.songJson(song)});
    }
  }

  @override
  void moveInQueue({
    required bool upNext,
    required int from,
    required int to,
    required String id,
  }) {
    _changedHere();
    _send({
      'cmd': 'queue_move',
      'list': upNext ? 'up_next' : 'base',
      'from': from,
      'to': to,
      'id': id,
    });
  }

  @override
  void dropFromQueue({
    required bool upNext,
    required int index,
    required String id,
  }) {
    _changedHere();
    _send({
      'cmd': 'queue_drop',
      'list': upNext ? 'up_next' : 'base',
      'index': index,
      'id': id,
    });
  }

  void _sendSong(String cmd, Song song) {
    if (!Handoff.shared(song)) {
      _notices.add(tr.songOnlyHere);
      return;
    }
    _send({'cmd': cmd, 'song': Handoff.songJson(song)});
  }

  // ----- Orders from the others, done here -----

  /// Waits for orders while the shared library is on.
  void start() {
    if (_started) return;
    _started = true;
    unawaited(_listen());
  }

  Future<void> _listen() async {
    while (!_disposed) {
      await _awake();
      if (_disposed) return;
      if (!_isOn()) {
        if (_target != null) _leave();
        await Future.delayed(_retryAfter);
        continue;
      }
      try {
        final r = await _client
            .get(Uri.parse('$_api/remote/orders?wait=$_wait'))
            .timeout(_waitLimit);
        if (_disposed) return;
        if (r.statusCode != 200) {
          await Future.delayed(_retryAfter);
          continue;
        }
        final orders =
            (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['orders'] as List? ??
            const [];
        for (final o in orders) {
          if (o is Map) await obey(o);
        }
        if (orders.isNotEmpty) {
          // So the one controlling sees it soon.
          unawaited(
            Future.delayed(_settle, () {
              if (!_disposed) unawaited(_handoff.reportNow());
            }),
          );
        }
      } catch (e) {
        logW('[Remote] orders: $e');
        if (_disposed) return;
        await Future.delayed(_retryAfter);
      }
    }
  }

  /// Does [order] here (one from another device).
  @visibleForTesting
  Future<void> obey(Map order) async {
    final cmd = order['cmd'];
    logI('[Remote] ${order['by'] ?? 'another device'}: $cmd');
    // Told what to play: this one plays it, so it stops controlling.
    if ((cmd == 'load' || cmd == 'take_over') && _target != null) {
      _leave(reopen: false);
    }
    // Controlling another, the player here plays nothing: only what to
    // play reaches it.
    if (_target != null) return;
    switch (cmd) {
      case 'play':
        await _player.play();
      case 'pause':
        await _player.pause();
      case 'seek':
        await _player.seek(
          Duration(milliseconds: (order['ms'] as num? ?? 0).toInt()),
        );
      case 'volume':
        final v = order['value'];
        if (PlayerStateModel.hasVolumeControl && v is num) {
          await _player.setVolume(v.toDouble());
        }
      case 'next':
        _queue.next();
      case 'previous':
        _queue.previous();
      case 'shuffle':
        _queue.setShuffle(order['on'] == true);
      case 'repeat':
        final mode = RepeatMode.values
            .where((m) => m.name == order['mode'])
            .firstOrNull;
        if (mode != null) _queue.setRepeat(mode);
      case 'jump':
        final id = order['id'];
        _handoff.jumpTo(
          (order['index'] as num? ?? 0).toInt(),
          id: id is String ? id : null,
        );
      case 'jump_up_next':
        final id = order['id'];
        _handoff.jumpToUpNext(
          (order['index'] as num? ?? 0).toInt(),
          id: id is String ? id : null,
        );
      case 'clear_up_next':
        _queue.clearUpNext();
      case 'load':
        final songs = await _handoff.songsFrom(
          order['songs'] as List? ?? const [],
        );
        if (songs.isEmpty) return;
        final from = order['from'], kind = order['from_kind'];
        final source = from is String && kind is String
            ? (kind: kind, name: from)
            : null;
        if (order['shuffled'] == true) {
          _queue.playShuffled(songs, from: source);
        } else {
          _queue.setBaseQueue(
            songs,
            startAt: (order['index'] as num? ?? 0).toInt(),
            from: source,
          );
        }
      case 'take_over':
        final state = order['state'];
        if (state is Map) await _continue(state);
      case 'remove':
        final id = (order['song'] as Map?)?['id'];
        // By its YouTube id: its row here has another number.
        if (id is String) {
          _queue.removeSong(Song.stream(youtubeId: id, title: '', author: ''));
        }
      case 'queue_move':
        final id = order['id'];
        if (id is! String) return;
        _handoff.moveIn(
          upNext: order['list'] == 'up_next',
          from: (order['from'] as num? ?? 0).toInt(),
          to: (order['to'] as num? ?? 0).toInt(),
          id: id,
        );
      case 'queue_drop':
        final id = order['id'];
        if (id is! String) return;
        _handoff.dropFrom(
          upNext: order['list'] == 'up_next',
          index: (order['index'] as num? ?? 0).toInt(),
          id: id,
        );
      case 'add_up_next' || 'play_next':
        final songs = await _handoff.songsFrom([order['song']]);
        if (songs.isEmpty) return;
        cmd == 'add_up_next'
            ? _queue.addToQueue(songs.first)
            : _queue.playNext(songs.first);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelPending();
    _notices.close();
    super.dispose();
  }
}
