// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/debug_window_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('hidden by default; F12 shows and hides it', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: DebugWindowSize(child: Text('app'))),
    );
    final readout = find.textContaining('×');

    expect(readout, findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pump();
    expect(readout, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pump();
    expect(readout, findsNothing);
    expect(find.text('app'), findsOneWidget);
  });
}
