// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/features/library/widgets/song_tile.dart';
import 'package:burbeat/shells/mobile/mini_player.dart';
import 'package:burbeat/shells/mobile/mobile_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/phone_shell.dart';

/// The phone's main pages, above all in landscape: the side panel, headers
/// that scroll away, and rows in line with the titles.
void main() {
  late PhoneShell shell;
  setUpAll(() async => shell = await PhoneShell.create());

  Rect rect(WidgetTester tester, Finder f) => tester.getRect(f);
  final page = find.byType(CustomScrollView);

  testWidgets('landscape: sections and mini player in the side panel', (
    tester,
  ) async {
    await shell.show(tester);
    expect(find.byType(MobileNavBar), findsNothing);
    expect(find.byType(MiniPlayer), findsNothing);
    expect(
      find.descendant(
        of: find.byType(MobileSidePanel),
        matching: find.text('Now playing'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Next'));
    await tester.tap(find.byTooltip('Previous'));
    expect(shell.queue.calls, ['next', 'previous']);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(shell.nav.current.route, AppRoute.home);
  });

  testWidgets('portrait keeps the bottom tabs and the floating mini player', (
    tester,
  ) async {
    await shell.show(tester, size: PhoneShell.portrait);
    expect(find.byType(MobileNavBar), findsOneWidget);
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(find.byType(MobileSidePanel), findsNothing);
  });

  testWidgets('landscape rows line up with the title, cutout or not', (
    tester,
  ) async {
    await shell.show(tester);
    final art = find.descendant(
      of: find.byType(SongTile).first,
      matching: find.byType(SongArtPlaceholder),
    );
    expect(
      rect(tester, art).left,
      rect(tester, find.text('Library').last).left,
    );
  });

  for (final (name, size, stays) in [
    ('landscape', PhoneShell.landscape, true),
    ('portrait', PhoneShell.portrait, false),
  ]) {
    testWidgets('$name: scrolling Library keeps the chips on top', (
      tester,
    ) async {
      await shell.show(tester, size: size);
      expect(find.byTooltip('Import a file').hitTestable(), findsOneWidget);

      await tester.drag(page, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Import a file').hitTestable(), findsNothing);
      expect(find.text('Playlists').hitTestable(), findsOneWidget);
      // The shuffle row fits beside them only in landscape.
      expect(
        find.text('Shuffle all').hitTestable(),
        stays ? findsOneWidget : findsNothing,
      );

      await tester.drag(page, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(
        rect(tester, find.text('Artist 12')).bottom,
        lessThan(size.height - 24),
        reason: 'the last row clears the gesture area',
      );
    });

    testWidgets('$name: filtering Library', (tester) async {
      await shell.show(tester, size: size);
      await tester.tap(find.byTooltip('Filter library'));
      await tester.pumpAndSettle();
      // The keyboard comes up: what's left still fits.
      tester.view.viewInsets = const FakeViewPadding(bottom: 200 * 2);
      tester.view.padding = const FakeViewPadding(left: 31 * 2, top: 36 * 2);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'song 12');
      await tester.pumpAndSettle();
      expect(find.byType(SongTile), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nothing');
      await tester.pumpAndSettle();
      expect(find.text('No matches.'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.byTooltip('Close filter'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Songs'), findsOneWidget);
      expect(shell.library.filter, isEmpty);
    });

    testWidgets('$name: a playlist\'s bar shows its name after scrolling', (
      tester,
    ) async {
      await shell.show(tester, size: size);
      await shell.openPlaylist(tester, 'Road trip');
      final name = find.text('Road trip');
      final play = find.bySemanticsLabel('Play');
      double barOpacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: name.first,
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;
      expect(barOpacity(), 0);

      await tester.drag(page, const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(barOpacity(), 1);
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
      await tester.tap(play.hitTestable().first);
      expect(shell.queue.calls, ['play 12']);

      await tester.drag(page, const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(barOpacity(), 0);
    });
  }

  testWidgets('Home: the songs go in two columns only in landscape', (
    tester,
  ) async {
    Future<bool> sideBySide(Size size) async {
      await shell.show(tester, size: size, route: AppRoute.home);
      final a = rect(tester, find.byType(SongTile).at(0));
      final b = rect(tester, find.byType(SongTile).at(1));
      return a.top == b.top && a.right <= b.left;
    }

    expect(await sideBySide(PhoneShell.landscape), isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(await sideBySide(PhoneShell.portrait), isFalse);
  });

  testWidgets('landscape Search: the box on top, and the searches scroll', (
    tester,
  ) async {
    await shell.show(tester, route: AppRoute.search);
    expect(find.text('Songs, artists or a link'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget, reason: 'only in the panel');
    expect(find.text('first search').hitTestable(), findsOneWidget);
  });

  testWidgets('typing a search is a place in the shell: the tabs and the '
      'mini player stay, and back leaves it', (tester) async {
    await shell.show(tester, size: PhoneShell.portrait, route: AppRoute.search);
    await tester.tap(find.text('Songs, artists or a link').first);
    await tester.pumpAndSettle();
    expect(shell.nav.current.typing, '');
    expect(find.byType(TextField), findsOneWidget);
    // Tests have no keyboard: as on the phone once it's down.
    expect(find.byType(MobileNavBar), findsOneWidget);
    expect(find.byType(MiniPlayer), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(shell.nav.current.typing, isNull);
    expect(shell.nav.current.route, AppRoute.search);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('tapping a search to change it puts the cursor at its end: '
      'nothing is selected, so typing goes on from it', (tester) async {
    await shell.show(tester, size: PhoneShell.portrait, route: AppRoute.search);
    final search = NavEntry(AppRoute.search, searchQuery: 'lantern harbor')
      ..searchResults = const [];
    shell.nav.go(search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('lantern harbor'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'lantern harbor');
    expect(
      field.controller!.selection,
      const TextSelection.collapsed(offset: 14),
    );
    // × still starts over.
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(field.controller!.text, isEmpty);
  });

  testWidgets("on the PC, seeing all the songs a search finds opens the "
      'library filtered by it', (tester) async {
    for (final from in [AppRoute.home, AppRoute.library]) {
      await shell.show(
        tester,
        size: const Size(1280, 720),
        route: from,
        desktop: true,
      );
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'artist 1');
      await tester.pump(const Duration(milliseconds: 50));
      // Artists 1, 10, 11 and 12: they fit.
      expect(find.textContaining('See all'), findsNothing);
      await tester.enterText(find.byType(TextField), 'song artist');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('See all 12 in your library'));
      await tester.pumpAndSettle();
      expect(shell.nav.current.route, AppRoute.library);
      expect(shell.library.filter, 'song artist');
      expect(shell.library.visibleSongs, hasLength(12));
      // Only the filter keeps the text.
      final filter = tester.widget<TextField>(
        find.widgetWithText(TextField, 'song artist'),
      );
      expect(filter.controller!.text, 'song artist');
      await tester.tap(find.byTooltip('Close filter'));
      await tester.pumpAndSettle();
      expect(shell.library.filter, '');
    }
  });
}
