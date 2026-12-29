// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:audio_session/audio_session.dart';

import '../../../../core/utils/logging.dart';

/// Plays along with the system's audio focus (Android) / audio session
/// interruptions (iOS), like other music apps do:
/// - starting playback asks for the focus, so other media apps pause (and
///   playback doesn't start while a call holds it);
/// - a call or other short interruption pauses, and playback resumes after
///   it if it was playing;
/// - another app taking over for good (a video, another music app) pauses,
///   without resuming;
/// - a short sound like a navigation prompt lowers the volume meanwhile;
/// - unplugging the headphones pauses.
class AudioFocus {
  AudioFocus({
    required this.isPlaying,
    required this.play,
    required this.pause,
    required this.duck,
    required this.requestFocus,
  });

  final bool Function() isPlaying;
  final Future<void> Function() play;
  final Future<void> Function() pause;

  /// Lower ([true]) or restore ([false]) the volume.
  final Future<void> Function(bool) duck;

  /// Asks the system for the audio focus; false if it was refused.
  final Future<bool> Function() requestFocus;

  /// Paused by a short interruption; resume when it ends.
  bool _resumeAfterInterruption = false;

  /// Wires this up to [session] and the player's [playing] stream.
  void attach(AudioSession session, Stream<bool> playing) {
    session.interruptionEventStream.listen(onInterruption);
    session.becomingNoisyEventStream.listen((_) => onBecomingNoisy());
    playing.listen(onPlayingChanged);
  }

  void onInterruption(AudioInterruptionEvent event) {
    logD('[AudioFocus] interruption ${event.type.name} begin=${event.begin}');
    if (event.begin) {
      switch (event.type) {
        case AudioInterruptionType.duck:
          unawaited(duck(true));
        case AudioInterruptionType.pause:
          if (isPlaying()) {
            _resumeAfterInterruption = true;
            unawaited(pause());
          }
        case AudioInterruptionType.unknown:
          _resumeAfterInterruption = false;
          if (isPlaying()) unawaited(pause());
      }
    } else {
      switch (event.type) {
        case AudioInterruptionType.duck:
          unawaited(duck(false));
        case AudioInterruptionType.pause:
          if (_resumeAfterInterruption) {
            _resumeAfterInterruption = false;
            unawaited(play());
          }
        case AudioInterruptionType.unknown:
          _resumeAfterInterruption = false;
      }
    }
  }

  void onBecomingNoisy() {
    _resumeAfterInterruption = false;
    if (isPlaying()) unawaited(pause());
  }

  Future<void> onPlayingChanged(bool playing) async {
    if (!playing) return;
    // Pressing play again means the user took over from an interruption.
    _resumeAfterInterruption = false;
    bool granted;
    try {
      granted = await requestFocus();
    } catch (e) {
      logW('[AudioFocus] could not request the audio focus: $e');
      return;
    }
    if (!granted) {
      logI('[AudioFocus] focus refused (e.g. a call); pausing');
      await pause();
    }
  }
}
