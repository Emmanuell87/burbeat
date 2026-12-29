// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/remote/state/remote_echo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  var now = DateTime(2026, 12, 23, 1);
  late RemoteEcho echo;
  setUp(() => echo = RemoteEcho(clock: () => now));

  Duration s(int seconds) => Duration(seconds: seconds);

  test(
    'a report sent before the seek got there keeps the bar where it went',
    () {
      echo.seeked(s(90), playing: true);
      now = now.add(const Duration(milliseconds: 400));
      // The old report (still near 0:30): ignored.
      var out = echo.settle(
        position: s(30),
        playing: true,
        shownPosition: s(90),
        shownPlaying: true,
      );
      expect(out.position, s(90));
      // The one after the seek: taken, and the next old one isn't kept off.
      now = now.add(const Duration(milliseconds: 600));
      out = echo.settle(
        position: s(91),
        playing: true,
        shownPosition: s(91),
        shownPlaying: true,
      );
      expect(out.position, s(91));
      out = echo.settle(
        position: s(30),
        playing: true,
        shownPosition: s(91),
        shownPlaying: true,
      );
      expect(out.position, s(30));
    },
  );

  test('with no word from there, its report wins after a while', () {
    echo.seeked(s(90), playing: false);
    now = now.add(RemoteEcho.window);
    final out = echo.settle(
      position: s(30),
      playing: false,
      shownPosition: s(90),
      shownPlaying: false,
    );
    expect(out.position, s(30));
  });

  test('play or pause pressed here stays until there it does the same', () {
    echo.pressed(false);
    var out = echo.settle(
      position: s(10),
      playing: true,
      shownPosition: s(10),
      shownPlaying: false,
    );
    expect(out.playing, isFalse);
    out = echo.settle(
      position: s(10),
      playing: false,
      shownPosition: s(10),
      shownPlaying: false,
    );
    expect(out.playing, isFalse);
    // Agreed once: a later play there (from its own screen) shows.
    out = echo.settle(
      position: s(10),
      playing: true,
      shownPosition: s(10),
      shownPlaying: false,
    );
    expect(out.playing, isTrue);
  });
}
