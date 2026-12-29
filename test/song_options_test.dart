// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/widgets/song_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Song _song(String youtubeId) => Song(
  youtubeId: youtubeId,
  title: 'Title $youtubeId',
  author: 'Artist',
  filePath: 'C:/none/$youtubeId.m4a',
);

/// Opens a library song's sheet from a button.
Future<void> _openSheet(WidgetTester tester, Song song) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showSongSheet(context, song, librarySongOptions(context, song)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a download\'s sheet: the song on top, no edit', (tester) async {
    await _openSheet(tester, _song('aBcDeFgHiJ2'));

    expect(find.text('Title aBcDeFgHiJ2'), findsOneWidget);
    expect(find.text('Artist'), findsOneWidget);
    for (final label in [
      'Play next',
      'Add to queue',
      'Add to playlist',
      'Delete from device',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Edit metadata'), findsNothing);
  });

  testWidgets('a local import can edit its metadata', (tester) async {
    await _openSheet(tester, _song('lcl_0001'));
    expect(find.text('Edit metadata'), findsOneWidget);
  });

  testWidgets('dragging it down closes it', (tester) async {
    await _openSheet(tester, _song('aBcDeFgHiJ2'));
    await tester.drag(find.text('Play next'), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsNothing);
  });
}
