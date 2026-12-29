// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/window_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final window = AppWindow.instance;
  late List<String> asked;
  late bool maximized;

  setUp(() {
    asked = [];
    maximized = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('window_manager'), (
          call,
        ) async {
          if (call.method == 'isMaximized') return maximized;
          if (call.method == 'isFullScreen') return false;
          asked.add(call.method);
          return true;
        });
    window.hasStrip.value = true;
  });

  tearDown(() {
    window.hasStrip.value = false;
    window.isMaximized.value = false;
  });

  Future<void> show(WidgetTester tester, {VoidCallback? onButton}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          builder: (_, child) => WindowButtonsOver(child: child!),
          home: Stack(
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: AppWindow.stripHeight,
                child: WindowDragArea(),
              ),
              Positioned(
                top: 4,
                left: 4,
                child: TextButton(
                  onPressed: onButton ?? () {},
                  child: const Text('back'),
                ),
              ),
            ],
          ),
        ),
      );

  testWidgets('the buttons do what they say, also over a dialog', (
    tester,
  ) async {
    await show(tester);
    showDialog<void>(
      context: tester.element(find.text('back')),
      builder: (_) => const AlertDialog(title: Text('Sure?')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Minimize'));
    await tester.tap(find.bySemanticsLabel('Maximize'));
    await tester.pump();
    maximized = window.isMaximized.value = true;
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Restore'));
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pump();
    expect(asked, ['minimize', 'maximize', 'unmaximize', 'close']);
    expect(find.text('Sure?'), findsOneWidget);
  });

  testWidgets('the strip moves the window and a double click maximizes it; its '
      'buttons act at once', (tester) async {
    var pressed = 0;
    await show(tester, onButton: () => pressed++);
    await tester.tap(find.text('back'));
    await tester.pump();
    expect(pressed, 1);

    await tester.dragFrom(const Offset(300, 20), const Offset(80, 40));
    expect(asked, ['startDragging']);
    asked.clear();
    await tester.tapAt(const Offset(300, 20));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(300, 20));
    await tester.pumpAndSettle();
    expect(asked, ['maximize']);
  });

  testWidgets('without the strip (the miniplayer, full screen) there are '
      'neither', (tester) async {
    await show(tester);
    window.hasStrip.value = false;
    await tester.pump();
    expect(find.byType(WindowButtons), findsNothing);
    await tester.dragFrom(const Offset(300, 20), const Offset(80, 40));
    expect(asked, isEmpty);
  });
}
