// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/library/widgets/song_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<({String title, String author})?> run(
    WidgetTester tester,
    Future<void> Function() interact,
  ) async {
    ({String title, String author})? result;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showSongMetaDialog(
                context,
                suggestedTitle: 'my_song',
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await interact();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    return result;
  }

  testWidgets('returns the trimmed title and artist', (tester) async {
    final result = await run(tester, () async {
      expect(find.text('Import file'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '  Song  ');
      await tester.enterText(find.byType(TextField).last, ' Band ');
      await tester.tap(find.text('Import'));
    });
    expect(result, (title: 'Song', author: 'Band'));
  });

  testWidgets('an empty title does not confirm; Cancel returns null', (
    tester,
  ) async {
    final result = await run(tester, () async {
      await tester.enterText(find.byType(TextField).first, '   ');
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(find.text('Import file'), findsOneWidget); // still open
      await tester.tap(find.text('Cancel'));
    });
    expect(result, isNull);
  });
}
