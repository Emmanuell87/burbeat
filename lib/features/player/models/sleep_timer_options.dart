// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import '../../../core/l10n/language.dart';

/// The sleep timer's choices, the same on every layout: after a time, or
/// when the current song ends.
abstract final class SleepTimerOptions {
  static List<({String label, Duration value})> get times => [
    for (final m in const [5, 10, 15, 30, 45])
      (label: tr.minutes(m), value: Duration(minutes: m)),
    (label: tr.hours(1), value: const Duration(hours: 1)),
  ];

  static String get endOfTrack => tr.endOfTrack;
  static String get turnOff => tr.turnOffTimer;

  /// What's left, for a set timer: "12:05 left", or the end-of-track note.
  static String status({Duration? remaining, required bool atEnd}) {
    if (atEnd) return tr.stopsAtSongEnd;
    final r = remaining ?? Duration.zero;
    final h = r.inHours;
    final m = r.inMinutes.remainder(60);
    final s = r.inSeconds.remainder(60).toString().padLeft(2, '0');
    final time = h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
    return tr.timeLeft(time);
  }
}
