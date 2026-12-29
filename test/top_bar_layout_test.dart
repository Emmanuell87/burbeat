// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/shells/desktop/top_bar_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search width grows from 300 at 720 to 460 at 1920', () {
    expect(TopBarLayoutDelegate.searchWidthFor(720), 300);
    expect(TopBarLayoutDelegate.searchWidthFor(1320), 380);
    expect(TopBarLayoutDelegate.searchWidthFor(1920), 460);
    expect(TopBarLayoutDelegate.searchWidthFor(600), 300, reason: 'clamped');
    expect(TopBarLayoutDelegate.searchWidthFor(3000), 460, reason: 'clamped');
  });

  Future<Rect> searchRect(
    WidgetTester t,
    double barWidth, {
    double trailing = 56,
  }) async {
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: barWidth,
            height: 48,
            child: CustomMultiChildLayout(
              delegate: TopBarLayoutDelegate(),
              children: [
                // A wide logo and a narrow action, like the real bar.
                LayoutId(
                  id: TopBarSlot.leading,
                  child: const SizedBox(width: 165, height: 24),
                ),
                LayoutId(
                  id: TopBarSlot.search,
                  child: const SizedBox(key: ValueKey('search'), height: 36),
                ),
                LayoutId(
                  id: TopBarSlot.trailing,
                  child: SizedBox(width: trailing, height: 40),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return t.getRect(find.byKey(const ValueKey('search')));
  }

  testWidgets('search is centered on the bar, not between the sides', (
    t,
  ) async {
    final r = await searchRect(t, 720);
    expect(r.width, 300);
    expect(r.center.dx, 360);
  });

  testWidgets('search never reaches the side blocks', (t) async {
    // 500 - (165 + 16) - (56 + 16) = 247 < 300.
    final r = await searchRect(t, 500);
    expect(r.width, 247);
    expect(r.left, 165 + 16);
  });

  testWidgets('it leaves the center before it gets narrower', (t) async {
    // The window's buttons and the actions, at the right.
    final r = await searchRect(t, 720, trailing: 230);
    expect(r.width, 720 - 165 - 230 - 32);
    final wide = await searchRect(t, 800, trailing: 250);
    expect(wide.width, TopBarLayoutDelegate.searchWidthFor(800));
    expect(wide.right, 800 - 250 - 16);
  });

  group('leadingFits', () {
    test('a narrow leading block leaves the search 300 at 720', () {
      // 720 - 2 * (136 + 16) = 416 >= 300.
      expect(TopBarLayoutDelegate.leadingFits(720, 136), isTrue);
    });

    test('a wide one would squeeze it', () {
      // 720 - 2 * (236 + 16) = 216 < 300.
      expect(TopBarLayoutDelegate.leadingFits(720, 236), isFalse);
    });

    test('the same block fits once the window is wide enough', () {
      // Needs w - 504 >= searchWidthFor(w): from about 817px.
      expect(TopBarLayoutDelegate.leadingFits(810, 236), isFalse);
      expect(TopBarLayoutDelegate.leadingFits(830, 236), isTrue);
    });
  });
}
