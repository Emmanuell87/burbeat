// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/core/utils/logging.dart';
import 'package:media_kit/media_kit.dart';

/// Bridges media_kit Player + QueueStateModel to system media controls.
///
/// While this device controls another (remote control), the notification
/// shows what plays there and its buttons play it there.
class MediaKitAudioHandler extends BaseAudioHandler with SeekHandler {
  final Player _player;
  final QueueStateModel _queue;

  // Held to keep subscriptions alive for the process lifetime; must NOT be
  // cancelled in stop() — see stop() for why.
  // ignore: unused_field
  StreamSubscription? _playingSub, _posSub, _bufSub, _completedSub;

  /// How far the real position may drift from the one the system works out
  /// before it is sent again.
  static const _maxDrift = Duration(seconds: 1);

  /// The app was swiped away from recents: the player stays closed for the
  /// system (no notification) until something plays again.
  bool _taskRemoved = false;

  PlayerStateModel get _model => _queue.player;

  /// Whether the last state sent was another device's.
  bool _sentRemote = false;

  MediaKitAudioHandler(this._player, this._queue) {
    _model.addListener(_onModel);
    _playingSub = _player.stream.playing.listen((_) => _emitState());
    _posSub = _player.stream.position.listen(_onPosition);
    _bufSub = _player.stream.buffering.listen((_) => _emitState());
    // Navigation on completion is driven solely by PlayerStateModel's
    // stream.completed listener. This handler only emits system media state.
    _completedSub = _player.stream.completed.listen((done) {
      _emitState(forceCompleted: done == true);
    });
  }

  // Through the player's model: there, or on the device this one controls.
  @override
  Future<void> play() => _model.play();

  @override
  Future<void> pause() => _model.pause();

  @override
  Future<void> stop() async {
    // Do NOT cancel subscriptions: BaseAudioHandler.onNotificationDeleted
    // calls stop() when the user dismisses the notification — cancelling here
    // leaves the handler deaf for the rest of the process lifetime.
    // Set _taskRemoved so stale position/buffering events don't resurrect the
    // notification after super.stop() sets the state to idle.
    logI('[AudioHandler] stop() — playing=${_player.state.playing}');
    _taskRemoved = true;
    if (_player.state.playing) await _player.pause();
    // Controlling another device: dismissing it doesn't stop the music
    // there; the notification comes back if it plays again.
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _model.seek(position);

  /// Swiping the app away from recents closes the player too: it pauses
  /// (which saves the position) and the notification and the foreground
  /// service go away. Reopening the app finds the song loaded, paused.
  @override
  Future<void> onTaskRemoved() async {
    logI('[AudioHandler] App removed from recents: closing the player');
    // Pause BEFORE setting _taskRemoved so the playing:false state is
    // published to the system (Java side keeps playing=true otherwise, and
    // won't call enterPlayingState if the process survives a later resume).
    await _player.pause();
    _taskRemoved = true;
    // Idle = no session for the system: audio_service drops the
    // notification and stops its service.
    await super.stop();
  }

  @override
  Future<void> skipToNext() async {
    // The queue change publishes the new MediaItem (see main.dart).
    _queue.next();
    _emitState();
  }

  @override
  Future<void> skipToPrevious() async {
    _queue.previous();
    _emitState();
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'setCurrentItem' && extras != null) {
      final uriStr = extras['artUri'] as String?;
      final ms = extras['durationMs'] as int?;
      final current = mediaItem.value;
      final id = extras['id'] as String;
      final item = MediaItem(
        id: id,
        title: (extras['title'] as String?) ?? '',
        artist: extras['artist'] as String?,
        artUri: (uriStr != null && uriStr.isNotEmpty)
            ? Uri.parse(uriStr)
            : null,
        // The decoded length (see 'setDuration') beats the stored one.
        duration: current?.id == id && current?.duration != null
            ? current!.duration
            : (ms != null && ms > 0 ? Duration(milliseconds: ms) : null),
        extras: extras['extras'] as Map<String, dynamic>?,
      );
      // The queue notifies for many reasons; repost the notification only
      // when what it shows changed.
      if (!_sameItem(current, item)) {
        mediaItem.add(item);
        logD("MediaItem published via customAction");
      }
      return true;
    }
    // The system needs the length to draw and advance its progress bar.
    if (name == 'setDuration' && extras != null) {
      final current = mediaItem.value;
      final ms = extras['durationMs'] as int?;
      if (current == null || ms == null || ms <= 0) return false;
      if (current.extras?['youtubeId'] != extras['youtubeId']) return false;
      final d = Duration(milliseconds: ms);
      if (current.duration != d) mediaItem.add(current.copyWith(duration: d));
      return true;
    }
    return super.customAction(name, extras);
  }

  /// The system media session works the position out on its own from the
  /// last state sent (position, time and speed), so the position ticks only
  /// matter when they jump: a seek, a new track, a repeat, a stall. Sending
  /// every tick kept the app busy many times a second in the background.
  void _onPosition(Duration position) {
    if (_model.remote != null) return; // nothing plays here
    final sent = playbackState.value;
    final drift = position - sent.position;
    if (drift.abs() > _maxDrift) _emitState();
  }

  /// The player's model changed: while it shows another device, the
  /// notification follows it (playing or paused, and a seek).
  void _onModel() {
    final remote = _model.remote != null;
    if (!remote && !_sentRemote) return; // the streams above cover it
    final sent = playbackState.value;
    if (remote != _sentRemote ||
        sent.playing != _model.isPlaying ||
        (_model.position - sent.position).abs() > _maxDrift) {
      _emitState();
    }
  }

  void _emitState({bool forceCompleted = false}) {
    final remote = _model.remote != null;
    _sentRemote = remote;
    final isPlaying = remote ? _model.isPlaying : _player.state.playing;
    final isBuffering = !remote && _player.state.buffering;
    final isCompleted = !remote && (forceCompleted || _player.state.completed);
    if (_taskRemoved) {
      // Stay closed (a late pause or position event must not bring the
      // notification back) until playback starts again.
      if (!isPlaying) return;
      _taskRemoved = false;
    }

    final controls = <MediaControl>[
      MediaControl.skipToPrevious,
      isPlaying ? MediaControl.pause : MediaControl.play,
      MediaControl.skipToNext,
    ];

    playbackState.add(
      playbackState.value.copyWith(
        controls: controls,
        androidCompactActionIndices: const [0, 1, 2],
        processingState: isCompleted
            ? AudioProcessingState.completed
            : isBuffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        playing: isPlaying,
        updatePosition: remote ? _model.position : _player.state.position,
        bufferedPosition: remote ? _model.position : _player.state.buffer,
        speed: remote ? 1.0 : _player.state.rate,
      ),
    );
  }

  static bool _sameItem(MediaItem? a, MediaItem b) =>
      a != null &&
      a.id == b.id &&
      a.title == b.title &&
      a.artist == b.artist &&
      a.artUri == b.artUri &&
      a.duration == b.duration &&
      a.extras?['youtubeId'] == b.extras?['youtubeId'];
}
