// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/nav_history.dart';
import 'package:flutter_test/flutter_test.dart';

NavHistory<String> history(String initial, {int maxLength = 50}) =>
    NavHistory(initial, samePlace: (a, b) => a == b, maxLength: maxLength);

void main() {
  test('starts with the initial place and nowhere to go', () {
    final h = history('library');
    expect(h.current, 'library');
    expect(h.canGoBack, isFalse);
    expect(h.canGoForward, isFalse);
    expect(h.back(), isNull);
    expect(h.forward(), isNull);
  });

  test('back and forward walk the visited places', () {
    final h = history('library')
      ..push('playlists')
      ..push('playlist:1');
    expect(h.back(), 'playlists');
    expect(h.back(), 'library');
    expect(h.canGoBack, isFalse);
    expect(h.forward(), 'playlists');
    expect(h.forward(), 'playlist:1');
    expect(h.canGoForward, isFalse);
  });

  test('visiting the current place again adds nothing', () {
    final h = history('library');
    expect(h.push('library'), isFalse);
    expect(h.entries, ['library']);
  });

  test('going somewhere new drops the forward entries', () {
    final h = history('library')
      ..push('playlists')
      ..push('settings');
    h.back(); // playlists
    h.back(); // library
    h.push('home');
    expect(h.entries, ['library', 'home']);
    expect(h.canGoForward, isFalse);
  });

  test('keeps at most maxLength entries, dropping the oldest', () {
    final h = history('p0', maxLength: 3);
    for (var i = 1; i <= 5; i++) {
      h.push('p$i');
    }
    expect(h.entries, ['p3', 'p4', 'p5']);
    expect(h.current, 'p5');
    expect(h.back(), 'p4');
  });

  group('removeWhere', () {
    test('drops a deleted place and merges the neighbours it separated', () {
      final h = history('playlists')
        ..push('playlist:1')
        ..push('playlists')
        ..push('playlist:2');
      h.removeWhere((e) => e == 'playlist:1', fallback: 'library');
      expect(h.entries, ['playlists', 'playlist:2']);
      expect(h.current, 'playlist:2');
    });

    test('when the current place goes, the one before it is current', () {
      final h = history('library')
        ..push('playlists')
        ..push('playlist:1')
        ..push('home');
      h.back(); // playlist:1 (current)
      h.removeWhere((e) => e == 'playlist:1', fallback: 'library');
      expect(h.entries, ['library', 'playlists', 'home']);
      expect(h.current, 'playlists');
      expect(h.forward(), 'home');
    });

    test('takes the next place when nothing is left before it', () {
      final h = history('playlist:1')..push('home');
      h.back();
      h.removeWhere((e) => e == 'playlist:1', fallback: 'library');
      expect(h.entries, ['home']);
      expect(h.current, 'home');
    });

    test('never leaves the history empty', () {
      final h = history('playlist:1');
      h.removeWhere((e) => e.startsWith('playlist:'), fallback: 'library');
      expect(h.entries, ['library']);
      expect(h.current, 'library');
    });
  });
}
