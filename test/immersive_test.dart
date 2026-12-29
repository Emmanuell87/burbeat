// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The player open on the whole screen (desktop): without touching anything
// its controls hide, and the artwork doesn't move.

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/features/player/state/immersive.model.dart';
import 'package:burbeat/features/player/widgets/controls/player_controls.widget.dart';
import 'package:burbeat/features/player/widgets/player_view/parts/artwork_pane.dart';
import 'package:burbeat/features/player/widgets/player_view/parts/player_top_bar.dart';
import 'package:burbeat/features/queue/widgets/queue_peek_tab.widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/phone_shell.dart';

void main() {
  late PhoneShell shell;
  const screen = Size(1600, 900);
  final full = AppWindow.instance.isFullScreen;

  setUpAll(() async {
    AppWindow.isSupported = true;
    shell = await PhoneShell.create();
  });
  tearDown(() => full.value = false);

  Future<TestGesture> open(WidgetTester t, {bool player = true}) async {
    await shell.show(t, size: screen, playerOpen: player, desktop: true);
    full.value = true;
    await t.pumpAndSettle();
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 300));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(500, 300));
    await t.pumpAndSettle();
    return mouse;
  }

  Future<void> rest(WidgetTester t) async {
    await t.pump(ImmersiveModel.rest);
    await t.pumpAndSettle();
  }

  bool barShows(WidgetTester t) =>
      t.getRect(find.byType(PlayerControls)).top < screen.height;
  double topBar(WidgetTester t) => t
      .widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byType(PlayerTopBar),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  testWidgets('after a while the controls hide; the mouse brings them back', (
    t,
  ) async {
    final mouse = await open(t);
    expect(barShows(t), isTrue);
    expect(topBar(t), 1);
    expect(
      t.getRect(find.byType(PlayerTopBar)).right,
      lessThan(t.getRect(find.byType(QueuePeekTab)).left),
    );
    // The artwork has the whole screen from the start: it won't move.
    expect(t.getRect(find.byType(ArtworkPane)), Offset.zero & screen);

    await t.pump(const Duration(seconds: 2));
    await mouse.moveTo(const Offset(600, 300));
    await t.pump(const Duration(seconds: 2));
    expect(barShows(t), isTrue); // it moved meanwhile

    await rest(t);
    expect(barShows(t), isFalse);
    expect(topBar(t), 0);
    expect(t.getRect(find.byType(ArtworkPane)), Offset.zero & screen);
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.none,
    );

    // A knock on the desk isn't the mouse moving.
    await mouse.moveTo(const Offset(601, 300));
    await t.pumpAndSettle();
    expect(barShows(t), isFalse);
    await mouse.moveTo(const Offset(640, 300));
    await t.pumpAndSettle();
    expect(barShows(t), isTrue);
    expect(topBar(t), 1);

    await rest(t);
    expect(barShows(t), isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
    await t.pumpAndSettle();
    expect(barShows(t), isTrue);
    await rest(t);
  });

  testWidgets('hidden, a click only brings them back', (t) async {
    final mouse = await open(t);
    final button = t.getCenter(find.byIcon(LucideIcons.minimize));
    await mouse.moveTo(button);
    await rest(t);
    expect(topBar(t), 0); // also with the mouse left on a button
    await mouse.down(button);
    await mouse.up();
    await t.pumpAndSettle();
    expect(topBar(t), 1);
    expect(full.value, isTrue);
    await rest(t);
  });

  testWidgets('a menu open, or a button held, keeps them', (t) async {
    final mouse = await open(t);
    await mouse.down(const Offset(500, 300));
    await rest(t);
    expect(barShows(t), isTrue);
    await mouse.up();
    await rest(t);
    expect(barShows(t), isFalse);

    await mouse.moveTo(const Offset(700, 300));
    await t.pump();
    final context = t.element(find.byType(ArtworkPane));
    showDialog<void>(context: context, builder: (_) => const Text('A menu'));
    await t.pumpAndSettle();
    await rest(t);
    await rest(t);
    expect(barShows(t), isTrue);
    Navigator.of(context).pop();
    await t.pumpAndSettle();
    await rest(t);
    expect(barShows(t), isFalse);
  });

  testWidgets('not with the player closed', (t) async {
    await open(t, player: false);
    await rest(t);
    expect(barShows(t), isTrue);
  });

  testWidgets('not in a window', (t) async {
    await open(t);
    full.value = false;
    await t.pumpAndSettle();
    await rest(t);
    expect(barShows(t), isTrue);
    // In a window the artwork stays above the bar.
    expect(
      t.getRect(find.byType(ArtworkPane)).bottom,
      t.getRect(find.byType(PlayerControls)).top,
    );
  });
}
