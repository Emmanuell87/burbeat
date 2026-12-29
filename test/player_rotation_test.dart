// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/shells/mobile/player/mobile_lyrics_page.dart';
import 'package:burbeat/shells/mobile/player/mobile_player_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/phone_shell.dart';

/// Turning the phone with the lyrics open: their page (portrait) becomes
/// the left panel (landscape) and back, and the player always fills the
/// screen (a page opening over it pushes it aside meanwhile).
void main() {
  late PhoneShell shell;
  setUpAll(() async => shell = await PhoneShell.create());

  Future<void> openLyrics(WidgetTester tester) async {
    await shell.show(tester, size: PhoneShell.portrait, playerOpen: true);
    await tester.tap(find.text('Line two').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  void expectFull(WidgetTester tester, {required bool landscape}) {
    final size = landscape ? PhoneShell.landscape : PhoneShell.portrait;
    expect(
      tester.getRect(find.byType(MobilePlayerPage, skipOffstage: false)),
      Offset.zero & size,
    );
  }

  testWidgets('lyrics page to landscape', (tester) async {
    await openLyrics(tester);
    await tester.pumpAndSettle();
    expect(find.byType(MobileLyricsPage), findsOneWidget);

    PhoneShell.turn(tester, PhoneShell.landscape);
    await tester.pumpAndSettle();
    expect(find.byType(MobileLyricsPage), findsNothing);
    expectFull(tester, landscape: true);
  });

  testWidgets('the queue sheet to landscape', (tester) async {
    await shell.show(tester, size: PhoneShell.portrait, playerOpen: true);
    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);

    PhoneShell.turn(tester, PhoneShell.landscape);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expectFull(tester, landscape: true);
  });

  testWidgets('landscape lyrics are their page from the first frame', (
    tester,
  ) async {
    await openLyrics(tester);
    await tester.pumpAndSettle();
    final line = find.text('Line two');
    PhoneShell.turn(tester, PhoneShell.landscape);
    await tester.pump();
    expect(find.byType(MobileLyricsPage), findsNothing);
    expectFull(tester, landscape: true);
    await tester.pumpAndSettle();

    PhoneShell.turn(tester, PhoneShell.portrait);
    // As painted: before what the views do once the frame is done.
    late Rect first;
    tester.binding.addPostFrameCallback((_) => first = tester.getRect(line));
    await tester.pump();
    // The player is already covered, and the page in its place with the
    // line being sung where it stays.
    expect(find.byType(MobilePlayerPage), findsNothing);
    expect(
      tester.getRect(find.byType(MobileLyricsPage)),
      Offset.zero & PhoneShell.portrait,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(line), first);

    // Closing it still animates.
    await tester.tap(find.byTooltip('Back to player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(MobileLyricsPage), findsOneWidget);
    await tester.pumpAndSettle();
    expectFull(tester, landscape: false);
  });

  testWidgets('landscape queue is its sheet from the first frame', (
    tester,
  ) async {
    await shell.show(tester, playerOpen: true);
    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    PhoneShell.turn(tester, PhoneShell.portrait);
    await tester.pump();
    final first = tester.getRect(find.byType(BottomSheet));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BottomSheet)), first);
  });

  testWidgets('turning while the lyrics page is still opening', (tester) async {
    await openLyrics(tester);
    PhoneShell.turn(tester, PhoneShell.landscape);
    await tester.pumpAndSettle();
    expect(find.byType(MobileLyricsPage), findsNothing);
    expectFull(tester, landscape: true);
  });

  testWidgets('there and back, at any moment, and closing it', (tester) async {
    await openLyrics(tester);
    for (final ms in [0, 16, 120, 400, 1000]) {
      PhoneShell.turn(tester, PhoneShell.landscape);
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      PhoneShell.turn(tester, PhoneShell.portrait);
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
    }
    await tester.pumpAndSettle();
    expect(find.byType(MobileLyricsPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back to player'));
    await tester.pumpAndSettle();
    expect(find.byType(MobileLyricsPage), findsNothing);
    expectFull(tester, landscape: false);
  });
}
