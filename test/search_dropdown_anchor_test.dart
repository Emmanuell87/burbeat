// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/search/widgets/search_dropdown_anchor.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opens on focus, closes on blur, and clicks inside land', (
    t,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var picked = 0;

    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 300,
                child: SearchDropdownAnchor(
                  focusNode: focus,
                  field: TextField(focusNode: focus),
                  dropdownBuilder: (_, width) => SizedBox(
                    width: width,
                    child: TextButton(
                      onPressed: () {
                        picked++;
                        focus.unfocus();
                      },
                      child: const Text('suggestion'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 200),
              const Text('elsewhere'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('suggestion'), findsNothing);

    await t.tap(find.byType(TextField), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(find.text('suggestion'), findsOneWidget, reason: 'opens on focus');

    // Clicking inside must not unfocus the field before the tap lands.
    await t.tap(find.text('suggestion'), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(picked, 1);
    expect(find.text('suggestion'), findsNothing, reason: 'closed on blur');

    // Tapping outside closes it.
    await t.tap(find.byType(TextField), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(find.text('suggestion'), findsOneWidget);
    await t.tap(find.text('elsewhere'), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(find.text('suggestion'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
