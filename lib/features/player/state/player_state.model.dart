// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/features/player/data/audio/mpv_tuning.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/utils/logging.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/player/state/seek_hold.dart';
import 'package:burbeat/features/remote/state/remote_echo.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';

/// Centralized playback state for the UI.
/// - Tracks playing, position, duration.
/// - Owns volume state (0.0–1.0) & mute toggle.
/// - Does NOT track download progress (move that to the download service).
class PlayerStateModel extends ChangeNotifier {
  final Player player = Player();
  QueueStateModel? _queue;
  final SettingsService? _settings;

  /// Injects the queue and wires completion-dependent behavior.
  void attachQueue(QueueStateModel q) {
    _queue = q;
  }

  // --- Remote control ---

  RemoteTarget? _remote;

  /// The device this one controls, or null when it plays here.
  RemoteTarget? get remote => _remote;

  /// This device's own volume, kept while it shows another's.
  double? _localVolume;
  Timer? _remoteTick;
  DateTime _remoteSeenAt = DateTime.now();
  Duration _remoteSeenPosition = Duration.zero;

  /// A seek, play or pause done here, kept until the other device says so.
  final _echo = RemoteEcho();

  /// Becomes the remote of [target]: the music here stops, and the player
  /// shows what [showRemote] says plays there.
  void controlRemotely(RemoteTarget target) {
    final first = _remote == null;
    _remote = target;
    _echo.clear();
    preloadNext(null, null); // its songs play there
    if (!first) return;
    _localVolume = volume;
    _slowTimer?.cancel();
    _holdNextStart = false;
    _awaitingAudio = false;
    _setLoading(false);
    player.stop();
    _remoteTick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!isPlaying || _remote == null) return;
      var at = _remoteSeenPosition + DateTime.now().difference(_remoteSeenAt);
      if (duration > Duration.zero && at > duration) at = duration;
      if (at.inMilliseconds ~/ 200 == position.inMilliseconds ~/ 200) return;
      position = at;
      if (_appVisible) notifyListeners();
    });
  }

  /// What plays on the device this one controls.
  void showRemote({
    required String trackId,
    required String title,
    required String author,
    String? background,
    required bool playing,
    required Duration position,
    Duration duration = Duration.zero,
    double? volume,
  }) {
    if (_remote == null) return;
    // Another song there: what was done to this one no longer matters.
    if (trackId != id) _echo.clear();
    final shown = _echo.settle(
      position: position,
      playing: playing,
      shownPosition: this.position,
      shownPlaying: isPlaying,
    );
    id = trackId;
    currentFile = 'remote:$trackId';
    backgroundUrl = background;
    this.title = title;
    this.author = author;
    isPlaying = shown.playing;
    this.duration = duration;
    _remoteAt(shown.position);
    if (volume != null) this.volume = volume;
    notifyListeners();
  }

  void _remoteAt(Duration at) {
    position = at;
    _remoteSeenPosition = at;
    _remoteSeenAt = DateTime.now();
  }

  /// Plays here again (the music came back, or the other device went
  /// away). The song shown stays until the queue opens one.
  void stopControlling() {
    if (_remote == null) return;
    _remote = null;
    _echo.clear();
    _remoteTick?.cancel();
    _remoteTick = null;
    final v = _localVolume;
    _localVolume = null;
    if (v != null) volume = v;
    isPlaying = false;
    notifyListeners();
  }

  // --- Transport (here, or sent to the device this one controls) ---

  Future<void> play() async {
    final r = _remote;
    if (r == null) return player.play();
    _echo.pressed(true);
    isPlaying = true;
    _remoteAt(position);
    notifyListeners();
    r.play();
  }

  Future<void> pause() async {
    final r = _remote;
    if (r == null) {
      _endedAt = null;
      return player.pause();
    }
    _echo.pressed(false);
    isPlaying = false;
    _remoteAt(position);
    notifyListeners();
    r.pause();
  }

  Future<void> playOrPause() => isPlaying ? pause() : play();

  Future<void> seek(Duration to) async {
    final r = _remote;
    if (r == null) return _jump(_within(to));
    _echo.seeked(to, playing: isPlaying);
    _remoteAt(to);
    notifyListeners();
    r.seek(to);
  }

  String? id; // Unique identifier for the current track
  String? currentFile;
  String? backgroundUrl;
  String? title;
  String? author;

  bool isMinimized = true;
  bool isPlaying = false;

  /// Waiting for audio for more than a moment: a streamed song starting,
  /// or the network stalling. The play buttons show a ring.
  bool isLoading = false;
  bool _awaitingAudio = false;
  Timer? _loadingTimer;

  /// Told the song, and how long it's been, when one from the network was
  /// asked to play and no sound came after [slowStart] (the PC it comes from
  /// or through may have stopped answering); then every [slowAgain] until it
  /// sounds. mpv alone waits over a minute for a source that says nothing.
  void Function(String trackId, Duration waited)? onSlowStart;
  static const slowAgain = Duration(seconds: 3);

  /// How long a song from the network may take to sound before
  /// [onSlowStart].
  Duration slowStart = const Duration(seconds: 8);

  /// Another time for the song at this address, instead of [slowStart];
  /// null: that one.
  Duration? Function(String filePath)? slowStartFor;
  Timer? _slowTimer;

  /// Whether the song was asked to play and no sound has come yet.
  bool get waitingForSound => _awaitingAudio;
  static const _loadingAfter = Duration(milliseconds: 300);

  Duration position = Duration.zero;

  /// Duration of the current track as decoded from its file. Reset to zero
  /// whenever a new track opens, and only set once libmpv confirms the
  /// length belongs to [currentFile] — so a non-zero value always belongs
  /// to [id].
  Duration duration = Duration.zero;

  final _trackDurations =
      StreamController<({String trackId, Duration duration})>.broadcast();

  /// Emits the decoded duration of a track each time the player reports it.
  /// The audio file is the source of truth for a song's length.
  Stream<({String trackId, Duration duration})> get trackDurations =>
      _trackDurations.stream;

  /// Decoded duration of [trackId]. Returns immediately if already known,
  /// otherwise waits for the player to report it (null on [timeout]).
  Future<Duration?> decodedDurationOf(
    String trackId, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (id == trackId && duration > Duration.zero) return duration;
    try {
      final event = await trackDurations
          .where((e) => e.trackId == trackId)
          .timeout(timeout)
          .first;
      return event.duration;
    } on TimeoutException {
      return null;
    } on StateError {
      return null; // stream closed (disposed)
    }
  }

  double _toPlatform(double v) {
    final x = v.clamp(0.0, 1.0);
    if (x <= 0.0001) return 0.0;
    return 20.0 + (x * 80.0);
  }

  double _fromPlatform(double p) {
    final x = p.clamp(0.0, 100.0);
    if (x <= 0.0001) return 0.0;
    return ((x - 20.0) / 80.0).clamp(0.0, 1.0);
  }

  /// Whether the app has its own volume control. Desktop only: on phones
  /// the hardware buttons set the volume, and a second one inside the app
  /// (which multiplies with it) only confuses.
  static final bool hasVolumeControl = !(Platform.isAndroid || Platform.isIOS);

  /// Normalized volume [0.0, 1.0]. Initialized from persisted settings
  /// (always full where there's no volume control).
  late double volume;

  /// Lowered for a moment while another app speaks (e.g. navigation).
  bool _ducked = false;

  /// Last non-zero volume (normalized) to restore on unmute.
  late double _lastNonZeroVolume;
  static const double _restoreThreshold = 0.05;

  /// Whether audio is effectively muted (volume == 0.0).
  bool get isMuted => volume <= 0.0001;

  /// Cache to restore volume after unmuting.
  StreamSubscription<double>? _volSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<String>? _errorSub;

  final _streamFailures =
      StreamController<({String id, String? title})>.broadcast();

  /// The title of a song heard by streaming that couldn't be played (the
  /// server is off or unreachable, or YouTube refused it).
  Stream<({String id, String? title})> get streamFailures =>
      _streamFailures.stream;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<bool>? _completedSub;
  bool _disposed = false;

  Timer? _positionSaveTimer;

  // --- Position updates for the UI ---
  // libmpv reports the position many times a second, and every listener of
  // this model rebuilds on each notify. The UI needs a few a second (a pixel
  // of the progress bar is about half a second of a song), and none while
  // the app is hidden: nothing is drawn, the work only burns battery.
  static const _positionUiStep = Duration(milliseconds: 200);
  final Stopwatch _sincePositionShown = Stopwatch()..start();
  Timer? _pendingPositionNotify;
  AppLifecycleListener? _lifecycle;

  /// Whether the position shows anywhere. Not in the bubble alone (desktop): the
  /// full window waits behind it, and would be redrawn for nobody.
  bool get _appVisible =>
      AppWindow.instance.showsPlayer &&
      switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached => false,
        _ => true,
      };

  /// Out of the bubble, or the miniplayer beside it: where the song is now.
  void _onBubble() {
    if (AppWindow.instance.showsPlayer) _showPosition();
  }

  final _seekHold = SeekHold();

  /// Moves the song playing here to [to]. Shown at once: the player's
  /// reports take a moment to agree (see [SeekHold]).
  Future<void> _jump(Duration to) {
    if (_opened) {
      _seekHold.seeked(to);
      position = to;
      _pendingPositionNotify?.cancel();
      if (_appVisible) _showPosition();
    }
    return player.seek(to);
  }

  /// As if the player had said the song is at [pos].
  @visibleForTesting
  void reportPosition(Duration pos) => _onPosition(pos);

  void _onPosition(Duration pos) {
    // While a song opens, what comes is still the one before (a last word
    // of it, always, if it was paused): not this one sounding.
    if (_remote != null || !_opened) return;
    position = _seekHold.shown(pos);
    if (_awaitingAudio && pos > Duration.zero) {
      _awaitingAudio = false;
      _setLoading(false);
    }
    if (!_appVisible || (_pendingPositionNotify?.isActive ?? false)) return;
    final wait = _positionUiStep - _sincePositionShown.elapsed;
    if (wait <= Duration.zero) {
      _showPosition();
    } else {
      // Trailing update, so the last position before a pause or a seek
      // still reaches the UI.
      _pendingPositionNotify = Timer(wait, _showPosition);
    }
  }

  /// [isLoading] turns on only after [_loadingAfter] (a local file starts
  /// sooner, without a flash of the ring) and off at once.
  void _setLoading(bool waiting) {
    _loadingTimer?.cancel();
    if (!waiting) {
      if (isLoading) {
        isLoading = false;
        notifyListeners();
      }
      return;
    }
    _loadingTimer = Timer(_loadingAfter, () {
      if (_disposed || isLoading) return;
      isLoading = true;
      notifyListeners();
    });
  }

  void _showPosition() {
    if (_disposed) return;
    _sincePositionShown.reset();
    notifyListeners();
  }

  // --- Sleep timer ---
  Timer? _sleepTimer;
  Timer? _sleepCountdown;
  Duration? _sleepRemaining;

  Duration? get sleepRemaining => _sleepRemaining;

  bool _sleepAtTrackEnd = false;

  /// The sleep timer is set to "end of track": when the song ends, the
  /// next one is loaded but doesn't start.
  bool get sleepAtTrackEnd => _sleepAtTrackEnd;

  /// The next track that opens stays paused (see [sleepAtTrackEnd]).
  bool _holdNextStart = false;

  // Freeze restore-cache updates while dragging the slider
  bool _freezeRestoreCache = false;
  double? _gestureStartVol;

  /// Call when slider drag starts (pass current UI volume).
  void beginVolumeGesture(double current) {
    _freezeRestoreCache = true;
    _gestureStartVol = current.clamp(0.0, 1.0);
  }

  /// Call when slider drag ends (pass final slider value).
  void endVolumeGesture(double finalValue) {
    final f = finalValue.clamp(0.0, 1.0);
    // Decide what to store:
    // - if it ended at 0 => restore the snapshot from gesture start
    // - if > 0 => store the final value
    if (_gestureStartVol != null) {
      final toRemember = (f <= 0.0001) ? _gestureStartVol! : f;
      if (toRemember > _restoreThreshold) {
        _lastNonZeroVolume = toRemember;
      }
    }
    _gestureStartVol = null;
    _freezeRestoreCache = false;
  }

  PlayerStateModel({SettingsService? settings}) : _settings = settings {
    final savedVolume = hasVolumeControl ? (settings?.volume ?? 1.0) : 1.0;
    volume = savedVolume;
    _lastNonZeroVolume = savedVolume > _restoreThreshold ? savedVolume : 1.0;
    // Apply persisted volume to the platform player on the next microtask
    // (player must be initialized before setVolume is called).
    Future.microtask(() => player.setVolume(_toPlatform(volume)));

    // Core playback streams
    _playingSub = player.stream.playing.listen((playing) {
      if (_remote != null) return;
      isPlaying = playing;
      if (playing) _endedAt = null;
      if (!playing && position.inMilliseconds > 0) {
        _settings?.setLastPositionMs(position.inMilliseconds);
      }
      notifyListeners();
    });

    _positionSub = player.stream.position.listen(_onPosition);
    // Mid-song stalls (the network); the start of a song is [openTrack]'s.
    _bufferingSub = player.stream.buffering.listen((buffering) {
      if (_remote != null) return;
      if (!_awaitingAudio) _setLoading(buffering);
    });
    _errorSub = player.stream.error.listen((error) {
      final file = currentFile;
      if (file == null || !file.startsWith('http')) return;
      logW('[Stream] "$title" failed: $error');
      if (!_awaitingAudio) return;
      _awaitingAudio = false;
      _setLoading(false);
      _streamFailures.add((id: id ?? '', title: title));
    });
    // Back on screen: show where the song is now.
    _lifecycle = AppLifecycleListener(onShow: _showPosition);
    AppWindow.instance.isBubble.addListener(_onBubble);
    AppWindow.instance.bubble.addListener(_onBubble);

    // The event only says "a length is known"; which file it belongs to is
    // checked against libmpv (see [_onDecoderDuration]). Zero events come
    // from media_kit's own reset on open/stop — [_resetTiming] covers that.
    if (player.platform case final NativePlayer native) {
      native.onLoadHooks.add(_onLoad);
    }
    _durationSub = player.stream.duration.listen((dur) {
      if (dur > Duration.zero && _remote == null) _onDecoderDuration();
    });

    _completedSub = player.stream.completed.listen((completed) async {
      logI('[PlayerState] listen completed: $completed');
      if (!completed || _remote != null) return;
      _seekHold.clear(); // it may start over from the beginning

      // Gapless: mpv went on to the next song by itself; the queue moves
      // on without opening it again.
      if (_preloaded case final next?) {
        if (await _wentOnTo(next.filePath)) {
          _movedOnTo(next);
          return;
        }
      }

      // Sleep timer at "end of track": stop here. The next song is loaded,
      // paused, so play picks up from it.
      if (_sleepAtTrackEnd) {
        _sleepAtTrackEnd = false;
        notifyListeners();
        if (_queue?.repeatMode == RepeatMode.one) {
          await player.seek(_soundStart());
          await player.pause();
          return;
        }
        _holdNextStart = true; // the next openTrack takes it
        final s = _queue?.handlePlaybackCompleted();
        if (s == null) await _stayOnLast(waits: false);
        return;
      }

      // Repeat ONE: restart same track at t=0
      if (_queue?.repeatMode == RepeatMode.one) {
        logI('[PlayerState] repeat=one → restart current track');
        await player.seek(_soundStart());
        await player.play();

        return;
      }

      //Other modes: move forward in the queue
      final s = _queue?.handlePlaybackCompleted();

      logI('[PlayerState] song next: $s');
      if (s == null) await _stayOnLast(waits: true);
    });

    _volSub = player.stream.volume.listen((platformValue) {
      // Ducked: [volume] keeps the level to restore.
      if (_ducked || _remote != null) return;
      final ui = _fromPlatform(platformValue);
      volume = ui;
      if (!_freezeRestoreCache && ui > _restoreThreshold) {
        _lastNonZeroVolume = ui;
      }
      notifyListeners();
    });

    // Saves position every 5 s while playing so closing the app mid-song
    // doesn't lose the current position (pause-event save alone is not enough).
    _positionSaveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (isPlaying && position.inMilliseconds > 0) {
        _settings?.setLastPositionMs(position.inMilliseconds);
      }
    });
  }

  /// The queue ended: its last song stays, paused where it starts, to play
  /// it again. [waits]: see [justEnded].
  Future<void> _stayOnLast({required bool waits}) async {
    _holdNextStart = false;
    final last = id;
    if (last == null || _queue?.current == null) return close();
    if (waits) _endedAt = DateTime.now();
    await player.pause();
    if (_disposed || _remote != null || id != last || isPlaying) return;
    await _jump(_soundStart());
    // The pause saved where it was, its end: opened again, it'd be there.
    _settings?.setLastPositionMs(0);
  }

  DateTime? _endedAt;
  static const _endedFor = Duration(seconds: 20);

  /// The queue ended by itself a moment ago, and nothing was played or
  /// paused since: songs that come now (a radio on its way) go on with it.
  bool get justEnded {
    final at = _endedAt;
    return at != null && DateTime.now().difference(at) < _endedFor;
  }

  /// The gain (dB) to play a track at, so every song sounds as loud
  /// (LoudnessBook; 0: as it is).
  double Function(String trackId)? gainFor;

  /// [trackId]'s gain for mpv, in dB.
  String _gainOf(String trackId) =>
      '${((gainFor?.call(trackId) ?? 0) * 10).round() / 10}';

  /// [trackId]'s start and end for mpv ('none': from the top, to the end).
  (String, String) _endsOf(String trackId) {
    final ends = soundEndsFor?.call(trackId);
    return (
      ends != null && ends.start > 0 ? '${ends.start}' : 'none',
      ends?.end != null ? '${ends!.end}' : 'none',
    );
  }

  /// Sets [trackId]'s gain before it opens, so it starts at its level (mpv
  /// takes commands in order). Through mpv's replaygain-fallback: the gain
  /// mpv applies to files without ReplayGain tags (with replaygain off, to
  /// every file), on top of the volume. The bundled mpv (0.36) has no
  /// volume-gain, and was built without its lavfi bridge: any `af=lavfi`
  /// filter stops the audio from starting.
  ///
  /// Always sent, never skipped as "already set": a song mpv went on to by
  /// itself (gapless) carries its own values, and mpv puts the earlier ones
  /// back when it ends.
  void _applyGain(String trackId) =>
      _setOption('replaygain-fallback', _gainOf(trackId));

  /// "Normalize volume" changed: the song playing takes it now.
  void refreshGain() {
    if (id case final trackId?) _applyGain(trackId);
    _queue?.syncPreload(); // and the next one, waiting in mpv
  }

  /// Where a track's sound starts and stops (seconds; end null: to the
  /// end), to skip the silence at its ends; null: play it all.
  ({double start, double? end})? Function(String trackId)? soundEndsFor;

  /// Where the song being opened starts and stops (mpv's `start` and
  /// `end`; at `end` the song is over and the next one plays), until mpv
  /// loads it. Set as it loads ([_onLoad]), not before: media_kit puts them
  /// back to none as the song before closes, after anything set ahead.
  (String, String)? _endsToLoad;

  /// mpv is loading a file: the song opened gets its start and end. One mpv
  /// went on to by itself (gapless) brought its own.
  Future<void> _onLoad() async {
    final ends = _endsToLoad;
    if (ends == null) return;
    _endsToLoad = null;
    final native = player.platform;
    if (native is! NativePlayer) return;
    try {
      await native.setProperty('start', ends.$1);
      await native.setProperty('end', ends.$2);
    } catch (e) {
      logW('[PlayerState] could not set the ends: $e');
    }
  }

  void _setOption(String name, String value) {
    final native = player.platform;
    if (native is! NativePlayer) return;
    native.setProperty(name, value).catchError((Object e) {
      logW('[PlayerState] could not set $name $value: $e');
    });
  }

  /// The song playing was just measured, or "Skip silence" changed: it
  /// stops where it should, and if it's still in its quiet start, jumps to
  /// the sound.
  void refreshEnds() {
    final trackId = id;
    if (trackId == null) return;
    _queue?.syncPreload();
    final (_, end) = _endsOf(trackId);
    // Already past where it stops: back to it first (see [_within]).
    final inside = _within(position);
    if (inside < position) unawaited(_jump(inside));
    _setOption('end', end); // mpv takes a new end for the file playing too
    final ends = soundEndsFor?.call(trackId);
    if (ends == null || ends.start <= 0) return;
    final start = Duration(milliseconds: (ends.start * 1000).round());
    if (duration > Duration.zero && position < start - _quietMargin) {
      unawaited(_jump(start));
    }
  }

  static const _quietMargin = Duration(milliseconds: 500);

  /// [to], but short of where the current song is over (its sound's end, or
  /// the file's, [length]). Past it mpv ends the song at once, and paused it
  /// goes on to the next one without a word.
  Duration _within(Duration to, {Duration? length}) {
    final trackId = id;
    var over = length ?? duration;
    final end = trackId == null ? null : soundEndsFor?.call(trackId)?.end;
    if (end != null) {
      final sound = Duration(milliseconds: (end * 1000).round());
      if (over <= Duration.zero || sound < over) over = sound;
    }
    final last = over - _quietMargin;
    return last > Duration.zero && to > last ? last : to;
  }

  /// Where the song playing starts again (repeat one): at its sound.
  Duration _soundStart() {
    final ends = id == null ? null : soundEndsFor?.call(id!);
    if (ends == null || ends.start <= 0) return Duration.zero;
    return Duration(milliseconds: (ends.start * 1000).round());
  }

  // ── Gapless ─────────────────────────────────────────────────────────────

  /// The next track, waiting in mpv's playlist after the one playing: mpv
  /// goes on to it by itself, with no gap, at its own gain, start and end.
  ({String trackId, String filePath, String options})? _preloaded;

  /// The track mpv went on to by itself: [openTrack] takes it as it is
  /// instead of opening it again.
  ({String trackId, String filePath})? _adopt;

  /// The current file finished opening (something added before that would
  /// be lost when the open replaces mpv's playlist).
  bool _opened = false;

  /// One change to mpv's playlist at a time, in order.
  Future<void> _playlistOps = Future.value();

  /// Puts [trackId] ([filePath]) after the song playing, in mpv's playlist
  /// (null: nothing there). Called by the queue whenever it changes.
  void preloadNext(String? trackId, String? filePath) {
    final native = player.platform;
    final can =
        native is NativePlayer &&
        _opened &&
        _remote == null &&
        !_sleepAtTrackEnd &&
        trackId != null &&
        filePath != null;
    final (start, end) = can ? _endsOf(trackId) : ('none', 'none');
    final want = can
        ? (
            trackId: trackId,
            filePath: filePath,
            options:
                'replaygain-fallback=${_gainOf(trackId)},'
                'start=$start,end=$end',
          )
        : null;
    if (want == _preloaded) return;
    final had = _preloaded;
    _preloaded = want;
    if (native is! NativePlayer) return;
    final file = currentFile;
    _playlistOps = _playlistOps.then((_) async {
      // A song opened meanwhile: its open emptied the playlist.
      if (currentFile != file) return;
      try {
        if (had != null) await native.command(['playlist-clear']);
        if (want != null && _preloaded == want) {
          await native.command([
            'loadfile',
            want.filePath,
            'append',
            want.options,
          ]);
        }
      } catch (e) {
        logW('[PlayerState] could not line up the next song: $e');
      }
    });
  }

  /// mpv plays [next], lined up behind the song that ended: the queue goes
  /// on to it, without opening it again.
  void _movedOnTo(({String trackId, String filePath, String options}) next) {
    if (_preloaded != next) return; // something else happened meanwhile
    _preloaded = null;
    final native = player.platform;
    if (native is NativePlayer) {
      _playlistOps = _playlistOps.then(
        (_) => native
            .command(['playlist-remove', '0'])
            .catchError(
              (Object e) => logW('[PlayerState] playlist-remove: $e'),
            ),
      );
    }
    _adopt = (trackId: next.trackId, filePath: next.filePath);
    final s = _queue?.handlePlaybackCompleted();
    _adopt = null;
    if (s != null) return;
    // It left the queue meanwhile: the queue's own stays, paused.
    final cur = _queue?.current?.youtubeId;
    if (cur == null) return close();
    _queue?.openAgain(cur, play: false);
  }

  /// Another file than the current song's is loaded. If it's the one lined
  /// up, mpv went on without telling (it doesn't when paused): the queue
  /// follows, or the screen would show one song and the player hold
  /// another. After a moment, for the usual notice to come first.
  Future<void> _checkMovedOn(String loadedPath) async {
    final next = _preloaded;
    if (next == null || !p.equals(loadedPath, next.filePath)) return;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (_disposed || _remote != null || _preloaded != next) return;
    final now = await _loadedMedia();
    if (now == null || _disposed || _preloaded != next) return;
    if (!p.equals(_withoutLongPathPrefix(now.path), next.filePath)) return;
    logW('[PlayerState] the player went on to ${next.trackId} by itself');
    _movedOnTo(next);
  }

  /// Whether mpv went on to [file] by itself (the song before it ended):
  /// its path turns to it within a moment.
  Future<bool> _wentOnTo(String file) async {
    final native = player.platform;
    if (native is! NativePlayer) return false;
    for (var i = 0; i < 40; i++) {
      try {
        final path = _withoutLongPathPrefix(await native.getProperty('path'));
        if (path == file || p.equals(path, file)) return true;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    return false;
  }

  /// Takes the song mpv went on to as the current one, without opening it.
  void _adopted(String trackId) {
    _opened = true;
    _setLoading(false);
    _awaitingAudio = false;
    // Its length, once mpv reads it (it may be as long as the one before:
    // no change, no event).
    for (final ms in [150, 600, 1500]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (!_disposed && id == trackId) _onDecoderDuration();
      });
    }
  }

  /// Open a track and start playing it ([play] false: loaded, paused).
  /// Loading a track does not change the player view; pass [reveal] to
  /// also expand it (the user picked a song).
  void openTrack({
    required String filePath,
    required String title,
    required String author,
    required String trackId,
    String? background,
    bool reveal = false,
    bool play = true,
  }) {
    // Controlling another device: its songs play there (see [remote]).
    if (_remote != null) return;
    _endedAt = null;
    id = trackId;
    currentFile = filePath;
    backgroundUrl = background;
    this.title = title;
    this.author = author;
    _resetTiming();
    _slowTimer?.cancel();
    // mpv already went on to it by itself (gapless): taken as it plays.
    final adopt = _adopt;
    _adopt = null;
    if (adopt != null &&
        adopt.trackId == trackId &&
        adopt.filePath == filePath) {
      _holdNextStart = false;
      _adopted(trackId);
      if (reveal) isMinimized = false;
      notifyListeners();
      return;
    }
    final start = play && !_holdNextStart;
    _holdNextStart = false;
    _awaitingAudio = start;
    _setLoading(start);
    _applyGain(trackId);
    _openFile(filePath, trackId, play: start);
    if (start) _watchStart(trackId, filePath);
    if (MpvTuning.diag) {
      Future.delayed(
        const Duration(seconds: 4),
        () => MpvTuning.report(player, title),
      );
    }
    if (reveal) isMinimized = false;
    notifyListeners();
  }

  /// See [onSlowStart].
  void _watchStart(String trackId, String filePath) {
    _slowTimer?.cancel();
    if (!filePath.startsWith('http')) return;
    void next(Duration wait, Duration waited) {
      _slowTimer = Timer(wait, () {
        if (_disposed || id != trackId || !_awaitingAudio) return;
        final now = waited + wait;
        next(slowAgain, now); // first: it may be opened again below
        if (!isPlaying) return; // paused meanwhile
        logW('[PlayerState] "$title" silent for ${now.inMilliseconds} ms');
        onSlowStart?.call(trackId, now);
      });
    }

    next(slowStartFor?.call(filePath) ?? slowStart, Duration.zero);
  }

  /// Done when [url] can be opened; null: now (the server that comes with
  /// the app takes a few seconds to start, more on a phone).
  Future<void>? Function(String url)? waitToOpen;

  /// Opens [filePath] in mpv (its playlist starts over with it); once
  /// open, the queue lines up the next song after it (gapless).
  Future<void> _openFile(
    String filePath,
    String trackId, {
    required bool play,
  }) {
    _opened = false;
    _preloaded = null;
    if (waitToOpen?.call(filePath) case final wait?) {
      final before = player.state.playing;
      // Not waited for by the caller: the app's launch is one.
      unawaited(
        wait.then((_) {
          if (_disposed || _remote != null) return null;
          if (id != trackId || currentFile != filePath) return null;
          // Play was pressed meanwhile.
          final pressed = !before && player.state.playing;
          return _openNow(filePath, trackId, play: play || pressed);
        }),
      );
      return Future.value();
    }
    return _openNow(filePath, trackId, play: play);
  }

  Future<void> _openNow(String filePath, String trackId, {required bool play}) {
    _endsToLoad = _endsOf(trackId);
    return player.open(Media(filePath), play: play).whenComplete(() {
      if (_disposed || id != trackId || currentFile != filePath) return;
      _opened = true;
      _queue?.syncPreload();
    });
  }

  /// Opens a track at [at] and plays it (continuing what another device
  /// played): loads it paused, seeks once its length is known, then plays
  /// ([play] false: stays paused there), so it doesn't start from 0:00 for
  /// a moment.
  Future<void> openTrackAt({
    required String filePath,
    required String title,
    required String author,
    required String trackId,
    required Duration at,
    String? background,
    bool play = true,
  }) async {
    openTrack(
      filePath: filePath,
      title: title,
      author: author,
      trackId: trackId,
      background: background,
      play: false,
    );
    if (at > Duration.zero) {
      if (duration == Duration.zero) {
        await player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => Duration.zero,
            );
      }
      if (id != trackId) return; // another song was picked meanwhile
      final end = duration;
      await player.seek(
        _within(
          end > Duration.zero && at >= end
              ? end - const Duration(seconds: 1)
              : at,
        ),
      );
    }
    if (id != trackId || !play) return;
    await player.play();
  }

  /// Restore a track from a previous session: open without auto-play, then
  /// seek to where it was once it has loaded. The seek waits in the
  /// background: the app starts with this (main awaits it before showing
  /// anything), and a song from the PC or streamed can take seconds to load,
  /// or never load if the PC can't be reached.
  Future<void> restoreTrack({
    required String filePath,
    required String title,
    required String author,
    required String trackId,
    String? background,
  }) async {
    id = trackId;
    currentFile = filePath;
    backgroundUrl = background;
    this.title = title;
    this.author = author;
    _resetTiming();
    isMinimized = true;
    notifyListeners();
    _applyGain(trackId);
    await _openFile(filePath, trackId, play: false);
    final savedPos = _settings?.lastPositionMs ?? 0;
    if (savedPos > 0) {
      unawaited(_seekWhenLoaded(trackId, Duration(milliseconds: savedPos)));
    }
  }

  /// Whether the current track reads the server's YouTube stream (its
  /// address has /play/) without having really started: playing and
  /// loaded, it keeps going from there.
  bool get onStreamNotStarted =>
      (currentFile?.contains('/play/') ?? false) &&
      !(isPlaying && duration > Duration.zero);

  /// Reads the current track from [filePath] instead, at the same place and
  /// playing or not as it was: when a better source turns up after it
  /// opened (at launch the phone sends a song of the PC to the YouTube
  /// stream until it knows the PC answers, a few seconds later).
  Future<void> switchSource(String trackId, String filePath) async {
    if (_remote != null) return;
    if (id != trackId || currentFile == filePath || !onStreamNotStarted) {
      return;
    }
    final at = duration > Duration.zero
        ? position
        : Duration(milliseconds: _settings?.lastPositionMs ?? 0);
    final play = isPlaying;
    logI('[PlayerState] $trackId from a better source than the stream');
    currentFile = filePath;
    _resetTiming();
    if (_awaitingAudio) _watchStart(trackId, filePath);
    notifyListeners();
    await _openFile(filePath, trackId, play: play);
    if (at > Duration.zero) unawaited(_seekWhenLoaded(trackId, at));
  }

  /// Seeks the restored track once loaded (seek only works once the media
  /// header is parsed: duration becomes non-zero). Not if another track
  /// opened meanwhile.
  Future<void> _seekWhenLoaded(String trackId, Duration at) async {
    var length = duration;
    if (length <= Duration.zero) {
      length = await player.stream.duration
          .firstWhere(
            (d) => d > Duration.zero || id != trackId,
            orElse: () => Duration.zero, // the player closed
          )
          .timeout(const Duration(seconds: 30), onTimeout: () => Duration.zero);
    }
    if (length <= Duration.zero || id != trackId || _disposed) return;
    await player.seek(_within(at, length: length));
  }

  /// Accepts a decoded length only if libmpv confirms it belongs to the
  /// current track's file. libmpv events are asynchronous and carry no file:
  /// after a quick switch B → A, B's length can arrive when [id] is already A.
  Future<void> _onDecoderDuration() async {
    final trackId = id;
    final file = currentFile;
    if (trackId == null || file == null) return;

    final loaded = await _loadedMedia();
    if (loaded == null || _disposed) return;
    final path = _withoutLongPathPrefix(loaded.path);
    if (id != trackId || !p.equals(path, file)) {
      if (id == trackId) unawaited(_checkMovedOn(path));
      return; // stale
    }

    if (duration == loaded.duration) return;
    duration = loaded.duration;
    _trackDurations.add((trackId: trackId, duration: loaded.duration));
    notifyListeners();
  }

  /// media_kit (>= 1.2.4) opens Windows files as `\\?\C:\…` (or
  /// `\\?\UNC\server\…`) to allow long paths, and libmpv reports that form
  /// back; strip it so the path compares equal to the one we opened.
  static String _withoutLongPathPrefix(String path) {
    if (path.startsWith(r'\\?\UNC\')) return '\\\\${path.substring(8)}';
    if (path.startsWith(r'\\?\')) return path.substring(4);
    return path;
  }

  /// File currently loaded by libmpv and its length, read as one consistent
  /// snapshot: `path` must be the same before and after reading `duration`.
  /// Null while no file is loaded or its length isn't known yet.
  Future<({String path, Duration duration})?> _loadedMedia() async {
    final native = player.platform;
    if (native is! NativePlayer) return null;
    try {
      final before = await native.getProperty('path');
      final seconds = double.tryParse(await native.getProperty('duration'));
      final after = await native.getProperty('path');
      if (before.isEmpty || before != after) return null;
      if (seconds == null || seconds <= 0) return null;
      return (
        path: before,
        duration: Duration(microseconds: (seconds * 1e6).round()),
      );
    } catch (_) {
      return null; // player disposed mid-read
    }
  }

  /// Reflects a metadata edit (title/author) if [trackId] is the current
  /// track, so the bar and player update without reopening it.
  void updateMetadata(
    String trackId, {
    required String title,
    required String author,
  }) {
    if (id != trackId) return;
    this.title = title;
    this.author = author;
    notifyListeners();
  }

  /// Clears the previous track's timing before a new media loads. Without
  /// this, [duration] keeps the old track's value until the new file is
  /// parsed, and readers can't tell which track it belongs to.
  void _resetTiming() {
    _seekHold.clear();
    position = Duration.zero;
    duration = Duration.zero;
  }

  /// Toggle mini / expanded UI state.
  void toggleMinimized() {
    isMinimized = !isMinimized;
    notifyListeners();
  }

  // --- Volume ---

  /// Lowers the volume ([on]) while another app speaks briefly, or restores
  /// it. Doesn't change [volume] or the saved setting.
  Future<void> setDucked(bool on) async {
    if (_ducked == on) return;
    _ducked = on;
    final level = _toPlatform(volume);
    await player.setVolume(on ? level * 0.5 : level);
  }

  /// Set normalized volume [0.0, 1.0], notify listeners, and persist.
  Future<void> setVolume(double v) async {
    final clamped = v.clamp(0.0, 1.0);
    final r = _remote;
    if (r != null) {
      if (!r.hasVolume) return;
      volume = clamped;
      notifyListeners();
      r.setVolume(clamped);
      return;
    }
    if (!_freezeRestoreCache && clamped > _restoreThreshold) {
      _lastNonZeroVolume = clamped;
    }
    volume = clamped;
    notifyListeners();
    await player.setVolume(_toPlatform(clamped));
    _settings?.setVolume(clamped);
  }

  /// Mute (volume → 0.0) keeping a cache to restore on unmute.
  Future<void> mute() async {
    if (!isMuted) {
      if (volume > 0.0001) {
        _lastNonZeroVolume = volume;
      }
      await setVolume(0.0);
    }
  }

  /// Unmute to last non-zero volume (or 1.0 as fallback).
  Future<void> unmute() async {
    final target = (_lastNonZeroVolume <= 0.0001) ? 1.0 : _lastNonZeroVolume;
    await setVolume(target);
  }

  Future<void> toggleMute() => isMuted ? unmute() : mute();

  /// Start a sleep timer that pauses playback after [duration].
  void setSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    _sleepAtTrackEnd = false;
    _sleepRemaining = duration;
    notifyListeners();

    _sleepTimer = Timer(duration, () {
      _endedAt = null;
      player.pause();
      _sleepRemaining = null;
      _sleepCountdown?.cancel();
      notifyListeners();
    });

    _sleepCountdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_sleepRemaining == null) return;
      _sleepRemaining = _sleepRemaining! - const Duration(seconds: 1);
      if (_sleepRemaining!.inSeconds <= 0) _sleepRemaining = Duration.zero;
      notifyListeners();
    });
  }

  /// Pause when the current song ends (instead of after a time).
  void setSleepAtTrackEnd() {
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    _sleepTimer = null;
    _sleepCountdown = null;
    _sleepRemaining = null;
    _sleepAtTrackEnd = true;
    preloadNext(null, null); // it stops at this song's end
    notifyListeners();
  }

  /// Cancel the active sleep timer without pausing.
  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    _sleepTimer = null;
    _sleepCountdown = null;
    _sleepRemaining = null;
    _sleepAtTrackEnd = false;
    _queue?.syncPreload();
    notifyListeners();
  }

  /// Stop playback & clear metadata/UI state. The open player closes too:
  /// there's nothing to show in it.
  void close() {
    _endedAt = null;
    isMinimized = true;
    _slowTimer?.cancel();
    _preloaded = null;
    _opened = false;
    _holdNextStart = false;
    _awaitingAudio = false;
    _setLoading(false);
    player.stop();
    id = null; // clear track id
    currentFile = null;
    backgroundUrl = null;
    title = null;
    author = null;
    isPlaying = false;
    position = Duration.zero;
    duration = Duration.zero;
    // keep volume as-is across closes (feels better for UX)
    notifyListeners();
  }

  @override
  void dispose() {
    _remoteTick?.cancel();
    _loadingTimer?.cancel();
    _slowTimer?.cancel();
    _bufferingSub?.cancel();
    _errorSub?.cancel();
    _streamFailures.close();
    _positionSaveTimer?.cancel();
    _pendingPositionNotify?.cancel();
    _lifecycle?.dispose();
    AppWindow.instance.isBubble.removeListener(_onBubble);
    AppWindow.instance.bubble.removeListener(_onBubble);
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    _disposed = true;
    _volSub?.cancel();
    _playingSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _completedSub?.cancel();
    _trackDurations.close();
    player.dispose();
    super.dispose();
  }
}
