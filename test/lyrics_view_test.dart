// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/widgets/lyrics_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

/// Lyrics already found, with the line being sung set by the test.
class _Lyrics extends ChangeNotifier implements LyricsModel {
  _Lyrics(this.lines);

  @override
  List<LyricLine> lines;
  @override
  LyricsStatus status = LyricsStatus.found;
  @override
  int currentIndex = -1;
  @override
  int seekCount = 0;
  @override
  bool synced = true;
  @override
  bool translating = false;
  @override
  List<String>? translation;
  @override
  TranslationStatus translationStatus = TranslationStatus.none;

  void translate(List<String>? to) {
    translation = to;
    notifyListeners();
  }

  void sing(int i) {
    currentIndex = i;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends Fake implements Player {
  Duration? seekedTo;

  @override
  Future<void> seek(Duration position) async => seekedTo = position;
}

class _PlayerState extends Fake implements PlayerStateModel {
  @override
  final _Player player = _Player();

  @override
  Future<void> seek(Duration to) => player.seek(to);
}

const _long =
    'a long line of lyrics that needs more than one row to fit in here';

void main() {
  late _Lyrics lyrics;
  late _PlayerState player;

  setUp(() {
    Provider.debugCheckInvalidValueType = null;
    lyrics = _Lyrics([
      const LyricLine(time: Duration(seconds: 1), text: _long),
      const LyricLine(time: Duration(seconds: 5), text: ''),
      const LyricLine(time: Duration(seconds: 9), text: 'short'),
    ]);
    player = _PlayerState();
  });

  Future<void> show(WidgetTester tester, {required bool phone}) =>
      tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<LyricsModel>.value(value: lyrics),
            Provider<PlayerStateModel>.value(value: player),
          ],
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 600,
                child: LyricsView(
                  fg: Colors.white,
                  accent: Colors.white,
                  phone: phone,
                  sizes: const (active: 24, inactive: 21),
                ),
              ),
            ),
          ),
        ),
      );

  /// Rows of a line as seen on screen: its height there over one row's.
  int rowsOf(WidgetTester tester, String text, double size) =>
      (tester.getRect(find.text(text)).height / (size * 1.25)).round();

  testWidgets('a line keeps its rows when it grows into the one sung', (
    tester,
  ) async {
    await show(tester, phone: true);
    final before = rowsOf(tester, _long, 21);
    expect(before, greaterThan(1));

    lyrics.sing(0);
    await tester.pumpAndSettle();
    expect(rowsOf(tester, _long, 24), before);
    expect(tester.getRect(find.text(_long)).height, closeTo(before * 30, 0.5));
  });

  testWidgets('the line sung grows smoothly, without jumps', (tester) async {
    await show(tester, phone: true);
    final heights = <double>[tester.getRect(find.text(_long)).height];
    lyrics.sing(0);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      heights.add(tester.getRect(find.text(_long)).height);
    }
    final steps = [
      for (var i = 1; i < heights.length; i++) heights[i] - heights[i - 1],
    ];
    // Always growing, never by much in one frame, and done in ~1 s.
    expect(steps.every((s) => s >= -0.01), isTrue);
    final total = heights.last - heights.first;
    expect(steps.every((s) => s < total * 0.15), isTrue);
    expect(heights.last, closeTo(rowsOf(tester, _long, 24) * 30, 0.5));
  });

  testWidgets('lines coming fast keep the list gliding, never stopping', (
    tester,
  ) async {
    lyrics = _Lyrics([
      for (var i = 0; i < 40; i++)
        LyricLine(
          time: Duration(seconds: i),
          text: 'line $i',
        ),
    ]);
    await show(tester, phone: true);
    lyrics.sing(10);
    await tester.pumpAndSettle();
    final list = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;

    // A new line every 250 ms, quicker than the list settles.
    final offsets = <double>[list.offset];
    for (var line = 11; line <= 16; line++) {
      lyrics.sing(line);
      for (var f = 0; f < 15; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        offsets.add(list.offset);
      }
    }
    final steps = [
      for (var i = 1; i < offsets.length; i++) offsets[i] - offsets[i - 1],
    ];
    // Moves down every frame once going (no stop and restart per line).
    expect(steps.skip(2).every((s) => s > 0), isTrue);

    // And ends with the last line where it belongs.
    await tester.pumpAndSettle();
    final view = tester.getRect(find.byType(SingleChildScrollView));
    final text = tester.getRect(find.text('line 16'));
    // The line's box: 14 of room above and below the text, 8 of gap.
    final box = text.height + 14 + 14 + 8;
    expect(text.top - 14 - view.top, closeTo((view.height - box) * 0.42, 1));
  });

  for (final phone in [true, false]) {
    testWidgets('the new line glides into place without bouncing back '
        '(${phone ? 'phone' : 'desktop'})', (tester) async {
      lyrics = _Lyrics([
        for (var i = 0; i < 40; i++)
          LyricLine(
            time: Duration(seconds: i),
            text: 'line $i',
          ),
      ]);
      await show(tester, phone: phone);
      lyrics.sing(10);
      await tester.pumpAndSettle();

      lyrics.sing(11);
      final tops = <double>[tester.getRect(find.text('line 11')).top];
      for (var f = 0; f < 90; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        tops.add(tester.getRect(find.text('line 11')).top);
      }
      final steps = [
        for (var i = 1; i < tops.length; i++) tops[i] - tops[i - 1],
      ];
      // It moves up the whole way: never back down at the end.
      expect(tops.last, lessThan(tops.first - 10));
      expect(steps.where((s) => s > 0.001), isEmpty, reason: '$steps');
    });
  }

  testWidgets('a pause is a gap on the phone and a note on desktop', (
    tester,
  ) async {
    await show(tester, phone: true);
    expect(find.text('♪'), findsNothing);

    await show(tester, phone: false);
    expect(find.text('♪'), findsOneWidget);
  });

  testWidgets('tapping a line jumps the song there', (tester) async {
    await show(tester, phone: true);
    await tester.tap(find.text('short'));
    await tester.pumpAndSettle();
    expect(player.player.seekedTo, const Duration(seconds: 9));
  });

  testWidgets('plain lyrics: said so, all to read, a tap seeks nothing', (
    tester,
  ) async {
    lyrics = _Lyrics([
      const LyricLine(time: Duration.zero, text: 'first verse'),
      const LyricLine(time: Duration.zero, text: ''),
      const LyricLine(time: Duration.zero, text: 'second verse'),
    ])..synced = false;
    await show(tester, phone: false);
    expect(find.text("These lyrics aren't synced"), findsOneWidget);
    // A blank line between verses is a gap, not a note.
    expect(find.text('♪'), findsNothing);
    await tester.tap(find.text('second verse'));
    await tester.pumpAndSettle();
    expect(player.player.seekedTo, isNull);
  });

  for (final phone in [true, false]) {
    testWidgets('the translation goes under its line, and the one being sung '
        'stays in place (${phone ? 'phone' : 'desktop'})', (tester) async {
      lyrics.lines = [
        for (var i = 0; i < 40; i++)
          LyricLine(
            time: Duration(seconds: i),
            text: 'line $i',
          ),
      ];
      lyrics.currentIndex = 20;
      await show(tester, phone: phone);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('line 20')).dy;

      lyrics.translate([
        for (var i = 0; i < 40; i++) i == 21 ? '' : 'linea $i',
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Automatic translation'), findsOneWidget);
      expect(find.text('linea 21'), findsNothing);
      final line = tester.getRect(find.text('line 20'));
      final under = tester.getRect(find.text('linea 20'));
      expect(under.top, greaterThanOrEqualTo(line.bottom - 1));
      expect(under.height, lessThan(line.height));
      expect((line.top - before).abs(), lessThan(30));

      // Moving on, it settles where it should, not past it.
      lyrics.sing(21);
      await tester.pumpAndSettle();
      final next = tester.getTopLeft(find.text('line 21')).dy;
      expect((next - before).abs(), lessThan(40));

      lyrics.translate(null);
      await tester.pumpAndSettle();
      expect(find.text('linea 20'), findsNothing);
    });
  }
}
