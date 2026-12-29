// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/shells/desktop/history_shortcuts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late AppNavigator nav;
  var enabled = true;

  Future<void> show(WidgetTester tester) {
    nav = AppNavigator()..goTo(AppRoute.home);
    return tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: nav,
        child: MaterialApp(
          home: HistoryShortcuts(
            enabled: () => enabled,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  setUp(() => enabled = true);

  Future<void> altArrow(WidgetTester tester, LogicalKeyboardKey arrow) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(arrow);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  }

  testWidgets('Alt+Left / Alt+Right walk the history', (tester) async {
    await show(tester);
    await altArrow(tester, LogicalKeyboardKey.arrowLeft);
    expect(nav.current.route, AppRoute.library);
    await altArrow(tester, LogicalKeyboardKey.arrowRight);
    expect(nav.current.route, AppRoute.home);
  });

  testWidgets('the arrows alone do nothing', (tester) async {
    await show(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(nav.current.route, AppRoute.home);
  });

  testWidgets('nothing moves while disabled', (tester) async {
    await show(tester);
    enabled = false;
    await altArrow(tester, LogicalKeyboardKey.arrowLeft);
    expect(nav.current.route, AppRoute.home);
  });

  testWidgets("the mouse's back and forward buttons", (tester) async {
    await show(tester);
    final center = tester.getCenter(find.byType(SizedBox));
    final back = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await back.up();
    expect(nav.current.route, AppRoute.library);
    final forward = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
      buttons: kForwardMouseButton,
    );
    await forward.up();
    expect(nav.current.route, AppRoute.home);
  });
}
