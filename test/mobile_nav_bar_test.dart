// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ui' show Tristate;

import 'package:burbeat/core/platform/form_factor.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/shells/mobile/mobile_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget bar(MobileTab current, ValueChanged<MobileTab> onTap) => MaterialApp(
    theme: AppTheme.theme,
    home: Scaffold(
      bottomNavigationBar: MobileNavBar(current: current, onTap: onTap),
    ),
  );

  testWidgets('shows the three tabs and reports the tapped one', (
    tester,
  ) async {
    final tapped = <MobileTab>[];
    await tester.pumpWidget(bar(MobileTab.home, tapped.add));

    for (final label in ['Home', 'Search', 'Library']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Library'));
    await tester.tap(find.text('Search'));
    expect(tapped, [MobileTab.library, MobileTab.search]);
  });

  testWidgets('marks only the current tab as selected', (tester) async {
    await tester.pumpWidget(bar(MobileTab.search, (_) {}));

    bool selected(String label) =>
        tester
            .getSemantics(find.bySemanticsLabel(label))
            .flagsCollection
            .isSelected ==
        Tristate.isTrue;
    expect(selected('Search'), isTrue);
    expect(selected('Home'), isFalse);
    expect(selected('Library'), isFalse);
  });

  test('the phone preview enlarges list rows and toggles back', () {
    expect(FormFactor.isMobile, isFalse, reason: 'tests run on desktop');
    expect(AppTextSize.rowTitle, 14);

    FormFactor.togglePreview();
    addTearDown(() {
      if (FormFactor.isPreview) FormFactor.togglePreview();
    });
    expect(FormFactor.isMobile, isTrue);
    expect(AppTextSize.rowTitle, 15);
    expect(AppTextSize.rowSubtitle, 13);

    FormFactor.togglePreview();
    expect(FormFactor.isMobile, isFalse);
    expect(AppTextSize.rowTitle, 14);
  });
}
