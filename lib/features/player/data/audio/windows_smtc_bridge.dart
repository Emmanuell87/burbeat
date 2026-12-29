// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:media_kit/media_kit.dart';
import 'package:smtc_windows/smtc_windows.dart';

/// Bridges media_kit Player + QueueStateModel to Windows SMTC
/// (System Media Transport Controls), so Bluetooth speakers and
/// hardware media keys can control playback on Windows.
///
/// While the PC controls another device, the keys play it there and Windows
/// shows what plays there.
class WindowsSmtcBridge {
  final SMTCWindows _smtc;
  final Player _player;
  final QueueStateModel _queue;

  StreamSubscription? _buttonSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _durationSub;
  StreamSubscription? _positionSub;

  WindowsSmtcBridge._(this._smtc, this._player, this._queue) {
    _buttonSub = _smtc.buttonPressStream.listen(_onButton);
    _playingSub = _player.stream.playing.listen(_onPlayingChanged);
    _durationSub = _player.stream.duration.listen(_onDurationChanged);
    _positionSub = _player.stream.position.listen(_onPositionChanged);
    _model.addListener(_onModel);
  }

  PlayerStateModel get _model => _queue.player;
  bool _shownRemote = false;
  bool? _shownPlaying;

  bool get _playing =>
      _model.remote != null ? _model.isPlaying : _player.state.playing;

  void _status(bool playing) {
    if (_shownPlaying == playing) return;
    _shownPlaying = playing;
    _smtc.setPlaybackStatus(
      playing ? PlaybackStatus.playing : PlaybackStatus.paused,
    );
  }

  /// Follows the other device while the PC controls it.
  void _onModel() {
    final remote = _model.remote != null;
    if (!remote && !_shownRemote) return;
    _shownRemote = remote;
    _status(_playing);
  }

  static Future<WindowsSmtcBridge> create(
    Player player,
    QueueStateModel queue,
  ) async {
    await SMTCWindows.initialize();
    final smtc = SMTCWindows(
      config: const SMTCConfig(
        playEnabled: true,
        pauseEnabled: true,
        stopEnabled: false,
        nextEnabled: true,
        prevEnabled: true,
        fastForwardEnabled: false,
        rewindEnabled: false,
      ),
    );
    return WindowsSmtcBridge._(smtc, player, queue);
  }

  void updateSong(Song song) {
    _smtc.updateMetadata(
      MusicMetadata(
        title: song.title,
        artist: song.author,
        albumArtist: song.author,
        thumbnail: (song.thumbnailUrl?.isNotEmpty ?? false)
            ? song.thumbnailUrl
            : null,
      ),
    );
    _shownPlaying = null;
    _status(_playing);
  }

  void _onButton(PressedButton button) {
    switch (button) {
      case PressedButton.play:
        _model.play();
      case PressedButton.pause:
        _model.pause();
      case PressedButton.next:
        _queue.next();
      case PressedButton.previous:
        _queue.previous();
      default:
        break;
    }
  }

  void _onPlayingChanged(bool playing) {
    if (_model.remote != null) return; // nothing plays here
    _status(playing);
  }

  void _onDurationChanged(Duration duration) {
    if (_model.remote != null) return;
    _smtc.updateTimeline(
      PlaybackTimeline(
        startTimeMs: 0,
        endTimeMs: duration.inMilliseconds,
        positionMs: _player.state.position.inMilliseconds,
      ),
    );
  }

  void _onPositionChanged(Duration position) {
    if (_model.remote != null) return;
    _smtc.updateTimeline(
      PlaybackTimeline(
        startTimeMs: 0,
        endTimeMs: _player.state.duration.inMilliseconds,
        positionMs: position.inMilliseconds,
      ),
    );
  }

  Future<void> dispose() async {
    _model.removeListener(_onModel);
    _buttonSub?.cancel();
    _playingSub?.cancel();
    _durationSub?.cancel();
    _positionSub?.cancel();
    await _smtc.disableSmtc();
    await _smtc.dispose();
  }
}
