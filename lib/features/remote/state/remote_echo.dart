// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// What the remote just did (a seek, play or pause), kept over what the
/// device controlled reports until it says the same: a report it sent
/// before the order got there would put the bar back for a moment.
class RemoteEcho {
  RemoteEcho({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// How long what was done here wins without the other device agreeing
  /// (an order lost, or refused there).
  static const window = Duration(seconds: 3);

  /// A report this close to where the seek should be now agrees.
  static const near = Duration(milliseconds: 1500);

  Duration? _seek;
  DateTime? _seekAt;
  bool? _playing;
  DateTime? _playingAt;

  /// The user moved to [to], [playing] or not.
  void seeked(Duration to, {required bool playing}) {
    _seek = to;
    _seekAt = _clock();
    _seekPlays = playing;
  }

  bool _seekPlays = false;

  /// The user pressed play or pause.
  void pressed(bool playing) {
    _playing = playing;
    _playingAt = _clock();
  }

  void clear() {
    _seek = _seekAt = _playing = _playingAt = null;
  }

  /// What to show for a report of [position] and [playing]: the report,
  /// or what was done here (in [shown]) while the report contradicts it.
  ({Duration position, bool playing}) settle({
    required Duration position,
    required bool playing,
    required Duration shownPosition,
    required bool shownPlaying,
  }) {
    final now = _clock();
    var outPlaying = playing;
    if (_playing case final mine?) {
      if (now.difference(_playingAt!) < window && mine != playing) {
        outPlaying = mine;
      } else {
        _playing = _playingAt = null;
      }
    }
    var outPosition = position;
    if (_seek case final to?) {
      final since = now.difference(_seekAt!);
      final expected = _seekPlays ? to + since : to;
      if (since < window && (position - expected).abs() > near) {
        outPosition = shownPosition;
      } else {
        _seek = _seekAt = null;
      }
    }
    return (position: outPosition, playing: outPlaying);
  }
}
