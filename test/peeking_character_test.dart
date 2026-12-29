// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The character over the phone's mini player: it moves only while music
// plays and it can be seen.

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/core/ui/character.dart';
import 'package:burbeat/shells/mobile/mini_player.dart';
import 'package:burbeat/shells/mobile/peeking_character.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/phone_shell.dart';

void main() {
  late PhoneShell shell;
  setUpAll(() async => shell = await PhoneShell.create());

  CharacterPose head(WidgetTester t) =>
      (t
              .widgetList<CustomPaint>(
                find.descendant(
                  of: find.byType(PeekingCharacter),
                  matching: find.byType(CustomPaint),
                ),
              )
              .map((c) => c.painter)
              .whereType<CharacterPainter>()
              .singleWhere((p) => p.parts == CharacterParts.head))
          .pose;

  /// How many times it changes in three seconds.
  Future<int> changes(WidgetTester t) async {
    var n = 0;
    var last = head(t);
    for (var i = 0; i < 150; i++) {
      await t.pump(const Duration(milliseconds: 20));
      if (head(t) != last) n++;
      last = head(t);
    }
    return n;
  }

  Future<void> show(WidgetTester t, {bool playing = true}) async {
    await shell.show(
      t,
      size: PhoneShell.portrait,
      route: AppRoute.library,
      playing: playing,
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 200));
  }

  testWidgets('it moves with music, and sleeps still paused', (t) async {
    await show(t);
    expect(await changes(t), inInclusiveRange(38, 48)); // 15 a second
    shell.player.change(playing: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(head(t).asleep, 1);
    expect(await changes(t), 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('still under the open player, and with the app out of sight', (
    t,
  ) async {
    await show(t);
    shell.player.toggleMinimized();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(await changes(t), 0);
    shell.player.toggleMinimized();
    await t.pump();
    expect(await changes(t), greaterThan(35));

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    // No timer left running: not even one that paints nothing.
    final before = head(t);
    await t.pump(const Duration(seconds: 5));
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    expect(head(t).peaks, before.peaks);
    expect(await changes(t), greaterThan(35));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('it stays over the player, away from the songs\' menus, and '
      'another song makes it hop', (t) async {
    await show(t);
    shell.player.change(id: 'one');
    await t.pump(const Duration(seconds: 1));
    final box = find.descendant(
      of: find.byType(PeekingCharacter),
      matching: find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter is CharacterPainter &&
            (w.painter! as CharacterPainter).parts == CharacterParts.head,
      ),
    );
    final still = t.getRect(box);
    final mini = t.getRect(find.byType(MiniPlayer));
    expect(still.right, lessThan(mini.right - 36));
    expect(still.top, greaterThan(mini.top - 56));

    shell.player.change(id: 'two');
    var most = 0.0;
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
      final up = still.top - t.getRect(box).top;
      if (up > most) most = up;
    }
    expect(most, closeTo(7, 0.5));
    expect(t.getRect(box), still);

    // A touch on it is for what's behind: the player stays closed.
    await t.tapAt(Offset(still.center.dx, mini.top - 12));
    await t.pump();
    expect(shell.player.isMinimized, isTrue);
    await t.pumpWidget(const SizedBox());
  });
}
