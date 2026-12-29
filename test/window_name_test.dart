// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/platform/app_window.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the window is named after the song playing, once each; after '
      'the app otherwise', (tester) async {
    final names = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async {
        if (call.method == 'setTitle') names.add(call.arguments['title']);
        return true;
      },
    );
    final window = AppWindow.instance;
    addTearDown(() => AppWindow.isSupported = false);

    window.nameAfter(title: 'Ride', author: 'A band'); // no window (phone)
    AppWindow.isSupported = true;
    window.nameAfter(author: 'A band'); // paused: it has that name already
    expect(names, isEmpty);

    window
      ..nameAfter(title: 'Ride', author: 'A band')
      ..nameAfter(title: 'Ride', author: 'A band')
      ..nameAfter(title: 'Alone', author: '')
      ..nameAfter(author: 'A band');
    await tester.pump();
    expect(names, ['Ride • A band', 'Alone', 'Burbeat']);
  });
}
