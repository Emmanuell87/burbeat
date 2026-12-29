// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/shells/desktop/desktop_sidebar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    bool expanded = true,
    bool? apiOnline = true,
    void Function(AppRoute)? onNavigate,
    VoidCallback? onToggle,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: Row(
          children: [
            SizedBox(
              height: 600,
              child: DesktopSidebar(
                width: expanded ? 150 : 68,
                expanded: expanded,
                currentRoute: AppRoute.library,
                apiOnline: apiOnline,
                onToggle: onToggle ?? () {},
                onNavigate: onNavigate ?? (_) {},
              ),
            ),
          ],
        ),
      ),
    ),
  );

  testWidgets('tapping a section navigates to it', (tester) async {
    AppRoute? went;
    await show(tester, onNavigate: (r) => went = r);
    await tester.tap(find.text('Playlists'));
    expect(went, AppRoute.playlists);
    await tester.tap(find.text('Settings'));
    expect(went, AppRoute.settings);
  });

  testWidgets('the toggle asks to collapse', (tester) async {
    var toggled = 0;
    await show(tester, onToggle: () => toggled++);
    await tester.tap(find.text('Collapse'));
    expect(toggled, 1);
  });

  testWidgets('collapsed, labels hide and become tooltips', (tester) async {
    await show(tester, expanded: false);
    await tester.pumpAndSettle();
    final label = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.text('Home'),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(label.opacity, 0);
    expect(find.byTooltip('Home'), findsOneWidget);
  });

  testWidgets('API status', (tester) async {
    await show(tester, apiOnline: null);
    expect(find.text('Checking…'), findsOneWidget);
    await show(tester, apiOnline: true);
    expect(find.text('Connected'), findsOneWidget);
    await show(tester, apiOnline: false);
    expect(find.text('Offline'), findsOneWidget);
  });
}
