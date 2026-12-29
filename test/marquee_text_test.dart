// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/marquee_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const long = 'A very long song title that never fits in the box';

  Future<void> pump(WidgetTester t, String text, {double width = 120}) =>
      t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: MarqueeText(text, style: const TextStyle(fontSize: 13)),
              ),
            ),
          ),
        ),
      );

  Finder inMarquee(Type type) => find.descendant(
    of: find.byType(MarqueeText),
    matching: find.byType(type),
  );

  /// Horizontal offset applied to the text (0 at rest at the start).
  double offsetOf(WidgetTester t) =>
      t.widget<Transform>(inMarquee(Transform)).transform.getTranslation().x;

  double opacityOf(WidgetTester t) =>
      t.widget<FadeTransition>(inMarquee(FadeTransition)).opacity.value;

  testWidgets('text that fits stays still', (t) async {
    await pump(t, 'Short', width: 400);
    await t.pump(const Duration(seconds: 10));
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.text('Short'), findsOneWidget);
  });

  testWidgets(
    'rests, slides only forward to the end, fades back to the start',
    (t) async {
      await pump(t, long);
      expect(offsetOf(t), 0);

      // Initial pause: still.
      await t.pump(const Duration(milliseconds: 2900));
      expect(offsetOf(t), 0);

      // Sample a whole cycle every 100ms.
      final offsets = <double>[];
      final opacities = <double>[];
      var sawEnd = false, backAtStart = false;
      for (var i = 0; i < 900 && !backAtStart; i++) {
        await t.pump(const Duration(milliseconds: 100));
        final o = offsetOf(t);
        if (offsets.isNotEmpty && o < offsets.last) sawEnd = true;
        if (sawEnd && o == 0 && opacityOf(t) == 1) backAtStart = true;
        offsets.add(o);
        opacities.add(opacityOf(t));
      }

      expect(backAtStart, isTrue, reason: 'never returned to the start');
      expect(offsets.reduce((a, b) => a < b ? a : b), lessThan(0));

      // Never moves backwards (right) while sliding: offsets only decrease
      // until the jump back to 0, which happens while faded out.
      final jump = offsets.lastIndexWhere((o) => o != 0);
      for (var i = 1; i <= jump; i++) {
        expect(offsets[i], lessThanOrEqualTo(offsets[i - 1]));
      }
      expect(
        opacities.any((o) => o < 0.5),
        isTrue,
        reason: 'returns to the start with a fade, not a slide',
      );
    },
  );

  testWidgets('a new text restarts from the beginning', (t) async {
    await pump(t, long);
    await t.pump(const Duration(seconds: 4));
    await t.pump(const Duration(milliseconds: 500));
    expect(offsetOf(t), lessThan(0));

    await pump(t, '$long (another song)');
    await t.pump();
    expect(offsetOf(t), 0);
    expect(opacityOf(t), 1);
  });
}
