// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/options_sheet.dart';
import 'package:burbeat/features/library/widgets/song_actions.dart';
import 'package:burbeat/features/library/widgets/song_options.dart';
import 'package:burbeat/features/playlists/widgets/playlist_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone's menus and text dialogs in landscape, where there's little
/// height (less with the keyboard up): nothing overflows, and what doesn't
/// fit can be scrolled to.
void main() {
  final song = Song(
    youtubeId: 'aBcDeFgHiJ1',
    title: 'Little Kites',
    author: 'Room Nine',
    filePath: 'animals.m4a',
  );

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) show, {
    double keyboard = 0,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(832, 384) * 3;
    tester.view.padding = const FakeViewPadding(top: 24 * 3);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
    addTearDown(tester.view.reset);
    late BuildContext screen;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme.copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    show(screen);
    await tester.pumpAndSettle();
  }

  List<SheetOption> options(int count, {void Function(int)? onTap}) => [
    for (var i = 1; i <= count; i++)
      SheetOption(
        icon: Icons.add,
        label: 'Option $i',
        onTap: () => onTap?.call(i),
      ),
  ];

  testWidgets('a song menu that fits still closes by dragging its options', (
    tester,
  ) async {
    await open(tester, (c) => showSongSheet(c, song, options(4)));
    expect(tester.getRect(find.text('Option 4')).bottom, lessThan(384));

    await tester.drag(find.text('Option 2'), const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.text('Option 2'), findsNothing);
  });

  testWidgets('a longer song menu scrolls to its last option', (tester) async {
    int? chosen;
    await open(
      tester,
      (c) => showSongSheet(c, song, options(5, onTap: (i) => chosen = i)),
    );
    final title = tester.getRect(find.text('Little Kites'));
    expect(tester.getRect(find.text('Option 5')).top, greaterThan(384));

    await tester.drag(find.text('Option 2'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Option 5')).bottom, lessThan(384));
    expect(tester.getRect(find.text('Little Kites')), title);

    await tester.tap(find.text('Option 5'));
    await tester.pumpAndSettle();
    expect(chosen, 5);
  });

  const keyboard = 200.0;
  final dialogs = <String, void Function(BuildContext)>{
    'New playlist': showCreatePlaylistDialog,
    'Edit metadata': (c) =>
        showSongMetaDialog(c, suggestedTitle: 'Little Kites', importing: false),
  };
  for (final MapEntry(key: name, value: show) in dialogs.entries) {
    testWidgets('$name fits with the keyboard up', (tester) async {
      await open(tester, show, keyboard: keyboard);
      final scroll = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(SingleChildScrollView),
      );
      final field = tester.getRect(find.byType(TextField).first);
      final visible = tester.getRect(scroll.first);
      expect(field.top, greaterThanOrEqualTo(visible.top));
      expect(field.bottom, lessThanOrEqualTo(visible.bottom));
      expect(
        tester.getRect(find.byType(FilledButton)).bottom,
        lessThanOrEqualTo(384 - keyboard),
      );
    });
  }
}
