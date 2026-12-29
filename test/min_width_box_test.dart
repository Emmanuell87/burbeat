// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/min_width_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(double width) => MaterialApp(
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: 100,
        child: const MinWidthBox(
          minWidth: 360,
          // A row that overflows when it gets less than ~300px.
          child: Row(
            children: [
              SizedBox(key: ValueKey('fixed'), width: 300),
              Expanded(child: SizedBox(key: ValueKey('flex'))),
            ],
          ),
        ),
      ),
    ),
  );

  testWidgets('fills the available width when there is room', (t) async {
    await t.pumpWidget(host(500));
    expect(t.getSize(find.byKey(const ValueKey('flex'))).width, 200);
    expect(t.takeException(), isNull);
  });

  testWidgets('keeps the minimum width when squeezed, without overflow', (
    t,
  ) async {
    await t.pumpWidget(host(34));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byKey(const ValueKey('flex'))).width, 60);
    // It still only takes the space it was given.
    expect(t.getSize(find.byType(MinWidthBox)).width, 34);
  });
}
