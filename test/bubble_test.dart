// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Where the bubble (desktop) goes: the edge it sticks to, and its place
// there, right against it or partly off the screen.

import 'dart:math' as math;

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/ui/character.dart';
import 'package:burbeat/shells/desktop/bubble.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A second screen, with a taskbar at the bottom.
  const area = Rect.fromLTWH(1920, 0, 1920, 1040);
  const size = AppWindow.bubbleSize;
  const hidden = size * AppWindow.bubbleTucked;

  test('it sticks to the nearest edge: left, right or top', () {
    expect(
      AppWindow.nearestEdge(area, const Offset(1980, 500)),
      BubbleEdge.left,
    );
    expect(
      AppWindow.nearestEdge(area, const Offset(3700, 500)),
      BubbleEdge.right,
    );
    expect(AppWindow.nearestEdge(area, const Offset(2900, 60)), BubbleEdge.top);
    // Never the bottom: the nearest side.
    expect(
      AppWindow.nearestEdge(area, const Offset(3400, 1030)),
      BubbleEdge.right,
    );
  });

  test('out, it is right against the edge; tucked, partly past it', () {
    const at = Offset(2500, 300);
    Offset place(BubbleEdge edge, bool out) =>
        AppWindow.bubblePlace(area, edge, at, out: out);
    expect(place(BubbleEdge.left, true), const Offset(1920, 300));
    expect(place(BubbleEdge.left, false), const Offset(1920 - hidden, 300));
    expect(place(BubbleEdge.right, true), const Offset(3840 - size, 300));
    expect(
      place(BubbleEdge.right, false),
      const Offset(3840 - size + hidden, 300),
    );
    expect(place(BubbleEdge.top, true), const Offset(2500, 0));
    expect(place(BubbleEdge.top, false), const Offset(2500, -hidden));
  });

  test('it stays inside the screen along its edge', () {
    expect(
      AppWindow.bubblePlace(
        area,
        BubbleEdge.right,
        const Offset(3800, 1100),
        out: true,
      ).dy,
      1040 - size - 8,
    );
    expect(
      AppWindow.bubblePlace(
        area,
        BubbleEdge.top,
        const Offset(1900, 5),
        out: true,
      ).dx,
      1928,
    );
  });

  test('high at a side, it leaves room on the screen for its wave', () {
    for (final edge in [BubbleEdge.left, BubbleEdge.right]) {
      expect(
        AppWindow.bubblePlace(area, edge, area.topLeft, out: true).dy,
        AppWindow.bubbleWave,
      );
    }
  });

  testWidgets('called, it hops into the screen and comes back', (t) async {
    const circle = Rect.fromLTWH(300, 100, size, size);
    Widget at(BubbleEdge edge, int calls) => Directionality(
      textDirection: TextDirection.ltr,
      child: BubbleView(
        calls: calls,
        at: (
          edge: edge,
          out: true,
          peek: false,
          circle: circle,
          mini: Rect.zero,
        ),
      ),
    );
    final character = find.byType(MouseRegion);
    for (final edge in BubbleEdge.values) {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(at(edge, 3));
      await t.pumpAndSettle();
      final still = t.getRect(character);
      final all = AppWindow.hopPlace(edge, circle);
      await t.pumpWidget(at(edge, 4));
      var most = 0.0;
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        final now = t.getRect(character);
        expect(all.expandToInclude(now), all); // never cut
        final moved = now.topLeft - still.topLeft;
        final inside = AppWindow.inwards(edge);
        final far = moved.dx * inside.dx + moved.dy * inside.dy;
        expect(far, greaterThan(-0.01));
        if (far > most) most = far;
      }
      expect(most, greaterThan(AppWindow.bubbleHopReach * 0.95));
      expect(t.getRect(character), still);
    }
  });

  testWidgets('another song: a smaller hop', (t) async {
    const circle = Rect.fromLTWH(300, 100, size, size);
    Widget view(int songs) => Directionality(
      textDirection: TextDirection.ltr,
      child: BubbleView(
        songs: songs,
        at: (
          edge: BubbleEdge.left,
          out: false,
          peek: false,
          circle: circle,
          mini: Rect.zero,
        ),
      ),
    );
    final character = find.byType(MouseRegion);
    await t.pumpWidget(view(1));
    final still = t.getRect(character);
    await t.pumpWidget(view(2));
    var most = 0.0;
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      final far = t.getRect(character).left - still.left;
      if (far > most) most = far;
    }
    expect(most, closeTo(AppWindow.bubbleSongReach, 0.5));
    expect(t.getRect(character), still);
  });

  test('its peaks move apart, never over where the wave may be', () {
    final tallest = <double>{};
    for (var s = 0.0; s < 60; s += 0.066) {
      final (a, b, c) = CharacterMotion.at(s).peaks;
      for (final peak in [a, b, c]) {
        expect(peak, inInclusiveRange(0.39, 1));
      }
      tallest.add((a - b).abs());
    }
    expect(tallest.reduce(math.max), greaterThan(0.4));
    const pose = CharacterPose(asleep: 0.2);
    expect(pose.moved(const CharacterMotion(blink: 1)).asleep, 1);
    expect(pose.moved(const CharacterMotion()), pose);
  });

  testWidgets('with music it moves a few times a second and blinks; paused, or '
      'under a full screen, it is still', (t) async {
    final app = AppWindow.instance;
    final before = app.fullScreenOver;
    addTearDown(() => app.fullScreenOver = before);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async => call.method == 'getId' ? 0 : null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'),
        null,
      ),
    );
    app.fullScreenOver = (_) => false;
    Widget view(bool alive) => Directionality(
      textDirection: TextDirection.ltr,
      child: BubbleView(
        playing: alive,
        alive: alive,
        at: (
          edge: BubbleEdge.right,
          out: false,
          peek: false,
          circle: const Rect.fromLTWH(300, 100, size, size),
          mini: Rect.zero,
        ),
      ),
    );
    CharacterPose now() =>
        (t
                .widgetList<CustomPaint>(find.byType(CustomPaint))
                .map((c) => c.painter)
                .whereType<CharacterPainter>()
                .single)
            .pose;
    // How many times it changes in [seconds], and whether it blinks.
    Future<(int, bool)> watch(int seconds) async {
      var changes = 0;
      var blinked = false;
      var last = now();
      for (var i = 0; i < seconds * 50; i++) {
        await t.pump(const Duration(milliseconds: 20));
        if (now() != last) changes++;
        last = now();
        blinked |= last.asleep == 1;
      }
      return (changes, blinked);
    }

    await t.pumpWidget(view(true));
    await t.pump(const Duration(milliseconds: 200));
    final (changes, blinked) = await watch(10);
    expect(changes, inInclusiveRange(130, 155)); // 15 a second
    expect(blinked, isTrue);

    app.fullScreenOver = (_) => true;
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect((await watch(5)).$1, 0);
    expect(now().asleep, 0); // not left with its eyes closed

    app.fullScreenOver = (_) => false;
    await t.pump(const Duration(seconds: 2));
    expect((await watch(3)).$1, greaterThan(35));

    await t.pumpWidget(view(false));
    await t.pump(const Duration(milliseconds: 200)); // it falls asleep
    expect((await watch(5)).$1, 0);
    expect(now().asleep, 1);
  });

  test('dragged by any border or corner, it follows the mouse', () {
    for (final edge in BubbleEdge.values) {
      for (final at in [area.topLeft, area.center, area.bottomRight]) {
        for (final (x, y) in [
          (-1.0, 0.0),
          (1.0, 0.0),
          (0.0, -1.0),
          (0.0, 1.0),
          (-1.0, 1.0),
          (1.0, 1.0),
          (1.0, -1.0),
          (-1.0, -1.0),
        ]) {
          final grip = Alignment(x, y);
          BubbleState wide(double side) {
            final l = AppWindow.bubbleLayout(area, edge, at, side, out: true);
            return (
              edge: edge,
              out: true,
              peek: true,
              circle: l.circle,
              mini: l.mini,
            );
          }

          final before = wide(300);
          final all =
              grip.withinRect(wide(310).mini) - grip.withinRect(before.mini);
          // Across the drag, the middle of a border doesn't count.
          final moved = Offset(all.dx * x.abs(), all.dy * y.abs());
          // The border next to the bubble, or against the screen's end,
          // doesn't move: nothing to follow.
          if (moved.distance < 1) continue;
          // Next to the bubble the grip isn't offered.
          final next = switch (edge) {
            BubbleEdge.left => x == -1,
            BubbleEdge.right => x == 1,
            BubbleEdge.top => y == -1,
          };
          if (next) continue;
          expect(
            (AppWindow.gripMoves(before, grip) * 10 - moved).distance,
            lessThan(0.01),
            reason: '$edge $at $grip',
          );
        }
      }
    }
  });

  test('the miniplayer goes beside it, whole on the screen, and showing all '
      'of the bubble only moves the window', () {
    for (final edge in BubbleEdge.values) {
      for (final at in [area.topLeft, area.center, area.bottomRight]) {
        for (final side in [200.0, 300.0, 400.0]) {
          final out = AppWindow.bubbleLayout(area, edge, at, side, out: true);
          final tucked = AppWindow.bubbleLayout(
            area,
            edge,
            at,
            side,
            out: false,
          );
          expect(tucked.circle, out.circle);
          expect(tucked.mini, out.mini);
          expect(
            out.window + out.circle.topLeft,
            AppWindow.bubblePlace(area, edge, at, out: true),
          );
          expect(
            tucked.window + tucked.circle.topLeft,
            AppWindow.bubblePlace(area, edge, at, out: false),
          );
          final mini = out.mini.shift(out.window);
          expect(area.expandToInclude(mini), area);
          expect(out.mini.width, side);
          // At the top the wave hangs between the two.
          final wave = AppWindow.wavePlace(edge, out.circle);
          final last = edge == BubbleEdge.top ? wave : out.circle;
          expect(out.mini.inflate(7).overlaps(last), isFalse);
          expect(out.mini.inflate(9).overlaps(last), isTrue);
          expect(out.mini.overlaps(wave), isFalse);
          final window = Offset.zero & out.size;
          expect(window.expandToInclude(wave), window);
          final shown = wave.shift(out.window);
          expect(shown.top, greaterThanOrEqualTo(area.top));
          // Resizing it, the window and the bubble stay.
          final other = AppWindow.bubbleLayout(area, edge, at, 250, out: true);
          expect(other.window, out.window);
          expect(other.size, out.size);
          expect(other.circle, out.circle);
          expect(window.expandToInclude(out.mini), window);
          expect(window.expandToInclude(out.circle), window);
        }
      }
    }
  });

  test('tucked it holds on to the edge, asleep if paused; out it lets go and '
      'wakes up, and looks at the miniplayer', () {
    for (final edge in BubbleEdge.values) {
      final circle = Offset.zero & const Size.square(size);
      CharacterPose pose({
        required bool out,
        bool peek = false,
        bool on = true,
      }) => bubblePose((
        edge: edge,
        out: out,
        peek: peek,
        circle: circle,
        mini: Rect.zero,
      ), playing: on);
      final tucked = pose(out: false);
      expect((tucked.grip, tucked.asleep), (1, 0));
      expect(pose(out: false, on: false).asleep, 1);
      final out = pose(out: true, on: false);
      expect((out.grip, out.asleep, out.wide), (0, 0, 1));

      // Its eyes and hands on the part that shows; the eyes, to the inside.
      final into = switch (edge) {
        BubbleEdge.left => const Offset(1, 0),
        BubbleEdge.right => const Offset(-1, 0),
        BubbleEdge.top => const Offset(0, 1),
      };
      double along(Offset at) => at.dx * into.dx + at.dy * into.dy;
      const cut = 2 * AppWindow.bubbleTucked - 1;
      expect(along(tucked.eyes), greaterThan(0.3));
      expect(along(tucked.hands.$1), greaterThan(cut));
      expect(along(tucked.hands.$2), greaterThan(cut));
      expect(along(pose(out: true, peek: true).eyes), greaterThan(0.2));

      // The wave stays where the window isn't cut, up or lying down.
      final room = AppWindow.wavePlace(edge, circle);
      for (final p in [
        tucked,
        pose(out: false, on: false),
        out,
        pose(out: true, peek: true),
      ]) {
        // Every point of its line, with what its outline adds.
        for (final line in CharacterPainter.shape(p).computeMetrics()) {
          for (var i = 0.0; i < line.length; i += 0.02) {
            final at = line.getTangentForOffset(i)!.position;
            final dot = Rect.fromCircle(
              center: circle.center + at * (0.945 * (size / 2 - 0.5)),
              radius: 0.055 * (size / 2 - 0.5),
            );
            final beyond = edge == BubbleEdge.top
                ? dot.bottom > size
                : dot.top < 0;
            if (beyond) {
              expect(
                dot.left,
                greaterThanOrEqualTo(room.left),
                reason: '$edge $dot',
              );
              expect(
                dot.right,
                lessThanOrEqualTo(room.right),
                reason: '$edge $dot',
              );
              expect(
                room.expandToInclude(circle).expandToInclude(dot),
                room.expandToInclude(circle),
              );
            }
          }
        }
      }
    }
  });
}
