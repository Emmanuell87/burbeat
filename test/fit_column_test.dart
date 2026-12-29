// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/fit_column.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int taps;

  setUp(() => taps = 0);

  /// Parts 100 and 150 tall (plus the 12 gap: 262), in a box [height] tall.
  Future<void> show(WidgetTester tester, double height) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 300,
          height: height,
          child: FitColumn(
            top: const SizedBox(key: Key('top'), height: 100),
            bottom: Column(
              children: [
                const SizedBox(height: 100),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox(
                    key: Key('button'),
                    width: 300,
                    height: 50,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Rect rectOf(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  testWidgets('with room: their own size, the rest between them', (
    tester,
  ) async {
    await show(tester, 400);
    expect(rectOf(tester, 'top'), const Rect.fromLTWH(0, 0, 300, 100));
    expect(rectOf(tester, 'button').bottom, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short phones (from 380 to 200 tall): all of it shrinks '
      'together and fits', (tester) async {
    for (final height in [380.0, 262.0, 240.0, 200.0]) {
      await show(tester, height);
      expect(tester.takeException(), isNull);
      final s = (height / 262).clamp(0.0, 1.0);
      expect(rectOf(tester, 'top').height, closeTo(100 * s, 0.01));
      // Still the full width once scaled, and down to the bottom edge.
      expect(rectOf(tester, 'top').width, closeTo(300, 0.01));
      expect(rectOf(tester, 'button').bottom, closeTo(height, 0.01));
      expect(rectOf(tester, 'button').height, closeTo(50 * s, 0.01));
    }
  });

  testWidgets('shrunk, a button answers where it shows', (tester) async {
    await show(tester, 200);
    await tester.tap(find.byKey(const Key('button')));
    expect(taps, 1);
    // Where it would be at full size (below the box) there's nothing.
    await tester.tapAt(const Offset(150, 230), kind: PointerDeviceKind.touch);
    expect(taps, 1);
  });
}
