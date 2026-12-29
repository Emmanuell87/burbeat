// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/player/models/sleep_timer_options.dart';
import 'package:burbeat/shells/mobile/player/player_parts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('player times read m:ss, and h:mm:ss from an hour on', () {
    expect(formatTime(Duration.zero), '0:00');
    expect(formatTime(const Duration(seconds: 89)), '1:29');
    expect(formatTime(const Duration(minutes: 12, seconds: 5)), '12:05');
    expect(
      formatTime(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });

  test('the sleep timer status reads the time left, or end of track', () {
    expect(
      SleepTimerOptions.status(
        remaining: const Duration(minutes: 12, seconds: 5),
        atEnd: false,
      ),
      '12:05 left',
    );
    expect(
      SleepTimerOptions.status(remaining: null, atEnd: true),
      'Stops at the end of this song',
    );
    expect(SleepTimerOptions.times.first.label, '5 minutes');
    expect(SleepTimerOptions.times.last.value, const Duration(hours: 1));
  });
}
