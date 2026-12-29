// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/app/navigation/current_place.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/search/data/search_suggestions.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/search/state/search_model.dart';
import 'package:burbeat/shells/desktop/desktop_search_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// No network: searches answer at once, links are "already in the library".
class FakeApi extends DownloadService {
  final searched = <String>[];
  final downloaded = <String>[];

  /// Downloads never finish (to see them in progress).
  bool stuck = false;

  @override
  Future<List<SearchResult>> searchYoutube(String query) async {
    searched.add(query);
    return const [];
  }

  /// The pasted links' songs asked for.
  final linksAsked = <String>[];

  @override
  Future<SearchResult?> songOfLink(String videoId) async {
    linksAsked.add(videoId);
    return null;
  }

  @override
  Future<List<String>> suggest(String query) async => suggested;

  @override
  Future<SuggestionsAnswer> suggestions(String query) async =>
      (texts: suggested, songs: const <SearchResult>[]);

  /// What YouTube Music suggests for any text.
  List<String> suggested = const [];

  @override
  Future<Never> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) async {
    downloaded.add(url);
    if (stuck) return Completer<Never>().future;
    throw DuplicateSongException(url);
  }
}

/// Remembers what was played.
class _Queue extends ChangeNotifier implements QueueStateModel {
  final played = <(List<Song>, int)>[];
  @override
  void setBaseQueue(List<Song> songs, {int startAt = 0, QueueSource? from}) =>
      played.add((songs, startAt));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_field_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    settings = await SettingsService.open(await DatabaseService().database);
  });

  late FakeApi api;
  late AppNavigator nav;
  late List<bool> focusChanges;
  late LibraryModel library;
  late _Queue queue;
  late List<String> seenInLibrary;

  Future<void> show(WidgetTester tester) async {
    api = FakeApi();
    nav = AppNavigator();
    focusChanges = [];
    seenInLibrary = [];
    final playlists = PlaylistsModel(settings);
    library = LibraryModel(settings);
    queue = _Queue();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DownloadService>.value(value: api),
          ChangeNotifierProvider.value(value: nav),
          ChangeNotifierProvider.value(value: playlists),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
          ChangeNotifierProvider(create: (_) => CurrentPlace(nav, playlists)),
          ChangeNotifierProvider(
            create: (_) => SearchModel(api: api, settings: settings, nav: nav),
          ),
          ChangeNotifierProvider(create: (_) => SongDownloads(api, library)),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: DesktopSearchField(
                  onFocusChange: focusChanges.add,
                  onSeeInLibrary: seenInLibrary.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Enter searches and goes to the results', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'lanterns');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.searched, ['lanterns']);
    expect(nav.current.route, AppRoute.search);
    expect(nav.current.searchQuery, 'lanterns');
  });

  testWidgets('the field follows the place: empty elsewhere, the search '
      'back on its results', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'lanterns');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    nav.back();
    await tester.pump();
    expect(find.text('lanterns'), findsNothing);
    nav.forward();
    await tester.pump();
    expect(find.text('lanterns'), findsOneWidget);
  });

  testWidgets('clearing a search goes back to where the user was', (
    tester,
  ) async {
    await show(tester);
    nav.goTo(AppRoute.playlists);
    await tester.enterText(find.byType(TextField), 'lanterns');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(nav.current.route, AppRoute.playlists);
    expect(find.text('lanterns'), findsNothing);
  });

  testWidgets('Enter on a pasted link shows its song, downloading nothing', (
    tester,
  ) async {
    await show(tester);
    nav.goTo(AppRoute.home);
    const link = 'https://youtu.be/abcdefghijk';
    await tester.enterText(find.byType(TextField), link);
    await tester.pump();
    expect(find.byTooltip('Download'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(nav.current.route, AppRoute.search);
    expect(api.linksAsked, ['abcdefghijk']);
    expect(api.downloaded, isEmpty);
    expect(api.searched, isEmpty);
  });

  testWidgets('the field\'s button downloads a pasted link at once, then '
      'clears', (tester) async {
    await show(tester);
    const link = 'https://youtu.be/abcdefghijk';
    await tester.enterText(find.byType(TextField), link);
    await tester.pump();
    await tester.tap(find.byTooltip('Download'));
    await tester.pumpAndSettle();
    expect(api.downloaded, [link]);
    expect(api.searched, isEmpty);
    expect(find.text(link), findsNothing);
    expect(find.text('This song is already in your library.'), findsOneWidget);
  });

  testWidgets('while the pasted link downloads, the field is free and shows '
      'its progress', (tester) async {
    await show(tester);
    api.stuck = true;
    await tester.enterText(
      find.byType(TextField),
      'https://youtu.be/abcdefghijk',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Download'));
    await tester.pump();
    await tester.pump();
    expect(find.text('https://youtu.be/abcdefghijk'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('reports its focus', (tester) async {
    await show(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusChanges.last, isTrue);
  });

  group('keyboard through the dropdown', () {
    /// Types "col" with one recent search and two suggestions showing.
    Future<void> typeWithRows(WidgetTester tester) async {
      await show(tester);
      final search = tester
          .element(find.byType(DesktopSearchField))
          .read<SearchModel>();
      // Saved for real (outside the test clock) before going on.
      await tester.runAsync(() async {
        search.history.clear();
        search.history.add('lanterns live');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      api.suggested = ['lanterns', 'lanterns harbor'];
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'lan');
      await tester.pump(const Duration(seconds: 1)); // suggestions arrive
      await tester.pumpAndSettle();
      expect(find.text('lanterns harbor'), findsOneWidget);
    }

    Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump();
    }

    Future<void> enter(WidgetTester tester) async {
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    testWidgets('↓ goes through recent searches, then suggestions; Enter '
        'searches the row', (tester) async {
      await typeWithRows(tester);
      await key(tester, LogicalKeyboardKey.arrowDown); // lanterns live
      await key(tester, LogicalKeyboardKey.arrowDown); // lanterns
      await key(tester, LogicalKeyboardKey.arrowDown); // lanterns harbor
      await enter(tester);
      expect(api.searched, ['lanterns harbor']);
      expect(nav.current.searchQuery, 'lanterns harbor');
    });

    testWidgets('↑ from the text goes to the last row; past the ends, back to '
        'the text', (tester) async {
      await typeWithRows(tester);
      await key(tester, LogicalKeyboardKey.arrowUp); // lanterns harbor
      await key(tester, LogicalKeyboardKey.arrowUp); // lanterns
      await key(tester, LogicalKeyboardKey.arrowDown); // lanterns harbor
      await key(tester, LogicalKeyboardKey.arrowDown); // the text again
      await enter(tester);
      expect(api.searched, ['lan']);
    });

    testWidgets('typing again starts over from the text', (tester) async {
      await typeWithRows(tester);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await tester.enterText(find.byType(TextField), 'lant');
      await tester.pump();
      await enter(tester);
      expect(api.searched, ['lant']);
    });

    testWidgets('Esc closes the dropdown, then leaves the field', (
      tester,
    ) async {
      await typeWithRows(tester);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.text('lanterns harbor'), findsNothing);
      expect(focusChanges.last, isTrue);
      expect(find.text('lan'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.escape);
      expect(focusChanges.last, isFalse);
    });

    testWidgets('after Esc, typing opens it again and Enter searches the '
        'text', (tester) async {
      await typeWithRows(tester);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.escape);
      await enter(tester);
      expect(api.searched, ['lan']);
    });

    testWidgets("the library's songs come first: a click, or ↓ and Enter, "
        'plays them there; Enter alone still searches', (tester) async {
      await show(tester);
      Song song(String id, String title) =>
          Song(id: 1, youtubeId: id, title: title, author: 'A', filePath: 'x');
      final other = song('other000001', 'Other');
      final mine = song('mine0000001', 'Lanterns');
      library
        ..add(mine)
        ..add(other);
      api.suggested = ['lanterns harbor'];

      Future<void> type(String text) async {
        await tester.tap(find.byType(TextField));
        await tester.enterText(find.byType(TextField), text);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }

      await type('lan');
      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Other'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Lanterns')).dy,
        lessThan(tester.getTopLeft(find.text('Online')).dy),
      );
      await tester.tap(find.text('Lanterns'));
      await tester.pumpAndSettle();
      expect(queue.played.single.$1, [other, mine]);
      expect(queue.played.single.$2, 1);
      // Nothing was searched, and the field is as before.
      expect(api.searched, isEmpty);
      expect(find.text('lan'), findsNothing);
      expect(focusChanges.last, isFalse);

      await type('lan');
      await key(tester, LogicalKeyboardKey.arrowDown);
      await enter(tester);
      expect(queue.played, hasLength(2));
      expect(api.searched, isEmpty);

      await type('lan');
      await enter(tester);
      expect(api.searched, ['lan']);
      expect(queue.played, hasLength(2));
    });

    testWidgets('with more than four songs, a row shows them all in the '
        'library; not with four', (tester) async {
      await show(tester);
      void add(int i) => library.add(
        Song(
          id: i,
          youtubeId: 'pilots0000$i',
          title: 'Song $i',
          author: 'Lantern Pilots',
          filePath: 'x',
        ),
      );
      Future<void> type() async {
        await tester.tap(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'pilots ');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }

      for (var i = 1; i <= 4; i++) {
        add(i);
      }
      await type();
      expect(find.text('Lantern Pilots'), findsNWidgets(4));
      expect(find.textContaining('in your library'), findsNothing);

      add(5);
      add(6);
      await tester.pumpAndSettle();
      expect(find.text('Lantern Pilots'), findsNWidgets(4));
      await tester.tap(find.text('See all 6 in your library'));
      await tester.pumpAndSettle();
      expect(seenInLibrary, ['pilots']);
      expect(focusChanges.last, isFalse);
      expect(find.text('pilots '), findsNothing);

      // With the keyboard: after the four songs.
      await type();
      for (var i = 0; i < 5; i++) {
        await key(tester, LogicalKeyboardKey.arrowDown);
      }
      await enter(tester);
      expect(seenInLibrary, ['pilots', 'pilots']);
      expect(queue.played, isEmpty);
      expect(api.searched, isEmpty);
    });
  });
}
