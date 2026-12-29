// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/player/widgets/controls/player_bar_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const leftKey = Key('left'),
      centerKey = Key('center'),
      rightKey = Key('right');

  /// Bar of [width] with side blocks of the given intrinsic widths; the
  /// left one wants [leftWant] (it gets capped by the layout).
  Future<void> pumpBar(
    WidgetTester t, {
    required double width,
    double leftWant = 400,
    double rightWidth = 260,
  }) async {
    // The default test surface is 800px wide; make room for wide bars.
    t.view.physicalSize = const Size(2400, 400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: width,
            height: 88,
            child: CustomMultiChildLayout(
              delegate: PlayerBarLayoutDelegate(),
              children: [
                LayoutId(
                  id: PlayerBarSlot.left,
                  child: SizedBox(key: leftKey, width: leftWant, height: 52),
                ),
                LayoutId(
                  id: PlayerBarSlot.center,
                  child: const SizedBox(key: centerKey, height: 60),
                ),
                LayoutId(
                  id: PlayerBarSlot.right,
                  child: SizedBox(key: rightKey, width: rightWidth, height: 40),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Rect rectOf(WidgetTester t, Key k) => t.getRect(find.byKey(k));

  for (final width in [720.0, 1000.0, 1366.0, 1920.0]) {
    testWidgets('no overlap and truly centered at $width px', (t) async {
      await pumpBar(t, width: width);
      final left = rectOf(t, leftKey);
      final center = rectOf(t, centerKey);
      final right = rectOf(t, rightKey);
      final bar = t.getRect(find.byType(CustomMultiChildLayout));
      expect(bar.width, width, reason: 'test surface too small');

      expect(center.left, greaterThanOrEqualTo(left.right));
      expect(center.right, lessThanOrEqualTo(right.left));
      expect(center.center.dx, closeTo(bar.center.dx, 0.5));
      expect(
        left.width,
        lessThanOrEqualTo(PlayerBarLayoutDelegate.leftMaxWidth(width) + 0.01),
      );
      expect(
        center.width,
        lessThanOrEqualTo(
          width * PlayerBarLayoutDelegate.centerMaxFactor(width) + 0.5,
        ),
      );
    });
  }

  testWidgets('wide windows cap the center at 40%', (t) async {
    await pumpBar(t, width: 1920, rightWidth: 200);
    expect(rectOf(t, centerKey).width, closeTo(1920 * 0.40, 0.5));
  });

  testWidgets('left block max is a fixed ~27.8% (200px at 720)', (t) async {
    expect(PlayerBarLayoutDelegate.leftMaxWidth(720), closeTo(200, 0.01));
    expect(PlayerBarLayoutDelegate.leftMaxWidth(1440), closeTo(400, 0.01));
    expect(PlayerBarLayoutDelegate.leftMaxWidth(1920), closeTo(533.3, 0.1));
  });

  testWidgets('narrow windows give the center all the free room', (t) async {
    // 720 - 2 * (260 + 16) = 168: limited by the side blocks, not by 55%.
    await pumpBar(t, width: 720);
    expect(rectOf(t, centerKey).width, closeTo(168, 0.5));
  });
}
