// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:audio_session/audio_session.dart';
import 'package:burbeat/features/player/data/audio/audio_focus.dart';
import 'package:flutter_test/flutter_test.dart';

/// A player that records what [AudioFocus] asked of it.
class _Player {
  bool playing = false;
  bool focusGranted = true;
  final calls = <String>[];

  late final focus = AudioFocus(
    isPlaying: () => playing,
    play: () async {
      calls.add('play');
      playing = true;
    },
    pause: () async {
      calls.add('pause');
      playing = false;
    },
    duck: (on) async => calls.add(on ? 'duck' : 'unduck'),
    requestFocus: () async {
      calls.add('focus');
      return focusGranted;
    },
  );

  void begin(AudioInterruptionType t) =>
      focus.onInterruption(AudioInterruptionEvent(true, t));
  void end(AudioInterruptionType t) =>
      focus.onInterruption(AudioInterruptionEvent(false, t));
}

void main() {
  test('starting playback asks for the focus', () async {
    final p = _Player();
    await p.focus.onPlayingChanged(true);
    expect(p.calls, ['focus']);
  });

  test('refused focus (a call going on) pauses', () async {
    final p = _Player()
      ..playing = true
      ..focusGranted = false;
    await p.focus.onPlayingChanged(true);
    expect(p.calls, ['focus', 'pause']);
  });

  test('a call pauses and playback resumes after it', () {
    final p = _Player()..playing = true;
    p.begin(AudioInterruptionType.pause);
    expect(p.calls, ['pause']);
    p.end(AudioInterruptionType.pause);
    expect(p.calls, ['pause', 'play']);
  });

  test('an interruption while paused does not start playback after', () {
    final p = _Player();
    p.begin(AudioInterruptionType.pause);
    p.end(AudioInterruptionType.pause);
    expect(p.calls, isEmpty);
  });

  test('another app taking over pauses for good', () {
    final p = _Player()..playing = true;
    p.begin(AudioInterruptionType.unknown);
    p.end(AudioInterruptionType.unknown);
    expect(p.calls, ['pause']);
  });

  test('pressing play during the interruption cancels the resume', () async {
    final p = _Player()..playing = true;
    p.begin(AudioInterruptionType.pause);
    p.playing = true; // the user pressed play
    await p.focus.onPlayingChanged(true);
    p.calls.clear();
    p.end(AudioInterruptionType.pause);
    expect(p.calls, isEmpty);
  });

  test('a navigation prompt lowers the volume, then restores it', () {
    final p = _Player()..playing = true;
    p.begin(AudioInterruptionType.duck);
    p.end(AudioInterruptionType.duck);
    expect(p.calls, ['duck', 'unduck']);
  });

  test('unplugging the headphones pauses without resuming', () {
    final p = _Player()..playing = true;
    p.focus.onBecomingNoisy();
    expect(p.calls, ['pause']);
  });
}
