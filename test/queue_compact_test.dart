// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/widgets/queue_item_tile.widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final song = Song(
    youtubeId: 'aBcDeFgHiJ1',
    title: 'Little Kites',
    author: 'Room Nine',
    filePath: 'animals.m4a',
  );

  Future<double> rowHeight(WidgetTester tester, {required bool compact}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: QueueItemTile(
              song: song,
              isCurrent: false,
              reorderIndex: 0,
              onTap: () {},
              compact: compact,
            ),
          ),
        ),
      ),
    );
    return tester.getSize(find.byType(QueueItemTile)).height;
  }

  testWidgets('a compact row is shorter, with title and artist', (
    tester,
  ) async {
    final normal = await rowHeight(tester, compact: false);
    final compact = await rowHeight(tester, compact: true);

    expect(compact, lessThanOrEqualTo(normal - 6));
    expect(find.text('Little Kites'), findsOneWidget);
    expect(find.text('Room Nine'), findsOneWidget);
  });
}
