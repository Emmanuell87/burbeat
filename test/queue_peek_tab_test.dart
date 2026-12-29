// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/queue/widgets/queue_peek_tab.widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the tab rests narrow, reaches the edge, opens the queue', (
    t,
  ) async {
    var opened = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 400,
              child: QueuePeekTab(
                peekWidth: 320,
                edgeWidth: 8,
                onOpen: () => opened++,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      t.getSize(find.byType(QueuePeekTab)).width,
      QueuePeekTab.restWidth + 8,
    );
    await t.tap(find.byType(QueuePeekTab));
    expect(opened, 1);
  });
}
