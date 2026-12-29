// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/inset_column.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('insets headers but lets the list reach the edges', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 400,
            child: InsetColumn(
              horizontal: 16,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(key: ValueKey('header'), height: 40),
                Expanded(child: SizedBox(key: ValueKey('list'))),
              ],
            ),
          ),
        ),
      ),
    );

    final header = t.getRect(find.byKey(const ValueKey('header')));
    expect(header.left, 16);
    expect(header.width, 268);

    final list = t.getRect(find.byKey(const ValueKey('list')));
    expect(list.left, 0);
    expect(list.width, 300);
  });
}
