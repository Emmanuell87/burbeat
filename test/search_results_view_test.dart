// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/platform/form_factor.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/downloads/widgets/keep_button.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/search/widgets/search_results_view.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Downloads that never finish on their own, so their state can be seen.
class StuckApi extends DownloadService {
  final cancels = <DownloadCancel>[];

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) {
    cancels.add(cancel!);
    onProgress!(0.5);
    return Completer<Song>().future;
  }
}

/// The queue: what was set playing, and the song playing.
class _Queue extends ChangeNotifier implements QueueStateModel {
  List<Song>? played;
  QueueSource? from;

  /// What a radio added after it.
  List<Song>? radio;

  @override
  Song? get current => played?.first;

  @override
  bool appendToBase(List<Song> songs, {required QueueSource? from}) {
    radio = songs;
    return true;
  }

  @override
  void setBaseQueue(List<Song> songs, {int startAt = 0, QueueSource? from}) {
    played = songs;
    this.from = from;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const hit = SearchResult(
    youtubeId: 'abcdefghijk',
    title: 'Hit',
    author: 'Band',
    duration: 200,
  );
  const other = SearchResult(
    youtubeId: 'zyxwvutsrqp',
    title: 'Other',
    author: 'Band',
    duration: 100,
  );

  const hit2 = SearchResult(
    youtubeId: 'hit2hit2hit',
    title: 'Hit 2',
    author: 'Band',
    duration: 150,
  );

  late SettingsService settings;
  late Directory covers;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_results_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    settings = await SettingsService.open(await DatabaseService().database);
    covers = await dir.createTemp('covers_');
  });

  late LibraryModel library;
  late SongDownloads downloads;
  late StuckApi api;
  late _Queue queue;

  Future<void> show(
    WidgetTester tester,
    List<SearchResult> results, {
    void Function(SearchResult)? onDownload,
  }) {
    api = StuckApi();
    library = LibraryModel(settings);
    downloads = SongDownloads(api, library);
    queue = _Queue();
    final stream = StreamSongs(
      settings: null,
      library: library,
      client: MockClient((r) async => http.Response('{}', 202)),
      coversDir: () async => covers,
    );
    return tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: downloads),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
          Provider.value(value: stream),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: SearchResultsView(
              query: 'hit song',
              results: results,
              onDownload: onDownload ?? (_) {},
              scrollKey: const PageStorageKey('search'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the count and each result with its length', (
    tester,
  ) async {
    await show(tester, [hit]);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('“hit song”'), findsOneWidget);
    expect(find.text('1 result'), findsOneWidget);
    expect(find.text('Top result'), findsOneWidget);
    expect(find.text('Hit'), findsOneWidget);
    expect(find.text('Band · ${hit.durationFormatted}'), findsOneWidget);
  });

  testWidgets('the top result, the next four beside it, the rest below', (
    tester,
  ) async {
    final many = [
      for (var i = 0; i < 7; i++)
        SearchResult(
          youtubeId: 'song_${i.toString().padLeft(6, '0')}',
          title: 'Song $i',
          author: 'Band',
          duration: 100 + i,
        ),
    ];
    await show(tester, many);
    expect(find.text('Top result'), findsOneWidget);
    expect(find.text('Songs'), findsOneWidget);
    expect(find.text('More results'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(6));
    // Beside: same height band, the card to the left of the rows.
    final card = tester.getTopLeft(find.text('Song 0'));
    final firstRow = tester.getTopLeft(find.text('Song 1'));
    expect(card.dx, lessThan(firstRow.dx));
    // Below: the rest starts under the band.
    expect(
      tester.getTopLeft(find.text('Song 5')).dy,
      greaterThan(tester.getTopLeft(find.text('Song 4')).dy),
    );
    expect(tester.getTopLeft(find.text('Song 5')).dx, lessThan(firstRow.dx));
  });

  testWidgets('in a narrow window the top result goes above the rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, [hit, other]);
    expect(
      tester.getTopLeft(find.text('Other')).dy,
      greaterThan(tester.getBottomLeft(find.text('Hit')).dy),
    );
  });

  testWidgets('no results', (tester) async {
    await show(tester, []);
    expect(find.text('0 results'), findsOneWidget);
    expect(find.text('No results found.'), findsOneWidget);
  });

  testWidgets('the heart keeps that result, and then it can be downloaded', (
    tester,
  ) async {
    final downloaded = <SearchResult>[];
    await show(tester, [hit, other], onDownload: downloaded.add);
    expect(find.byTooltip('Add to library'), findsNWidgets(2));
    final heart = tester.getCenter(find.byTooltip('Add to library').first);
    await tester.runAsync(() async {
      await tester.tapAt(heart);
      for (var i = 0; i < 100 && !library.has(hit.youtubeId); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // Real time here, not the test's.
      await Future<void>.delayed(KeepButton.rest);
    });
    addTearDown(() => library.deleteFromDisk(library.find(hit.youtubeId)!));
    final kept = library.find(hit.youtubeId)!;
    expect((kept.title, kept.duration, kept.isStream), ('Hit', 200, true));
    expect(downloaded, isEmpty);

    await tester.pump();
    expect(find.byTooltip('Add to library'), findsOneWidget); // the other one
    await tester.tapAt(heart);
    expect(downloaded, [same(hit)]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('on the phone, kept, it shows the arrow: there is no mouse', (
    tester,
  ) async {
    FormFactor.togglePreview();
    addTearDown(FormFactor.togglePreview);
    await show(tester, [hit]);
    expect(find.byIcon(LucideIcons300.download), findsNothing);
    library.add(
      Song.stream(youtubeId: 'abcdefghijk', title: 'Hit', author: 'Band'),
    );
    await tester.pump();
    expect(find.byIcon(LucideIcons300.download), findsOneWidget);
  });

  testWidgets('a downloaded song shows a full heart', (tester) async {
    await show(tester, [hit, other]);
    library.add(
      Song(
        youtubeId: hit.youtubeId,
        title: 'Hit',
        author: 'Band',
        filePath: 'x',
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(find.byTooltip('Downloaded'), findsOneWidget);
    expect(find.byTooltip('Add to library'), findsOneWidget); // the other
  });

  testWidgets('one in the library without its file, an outlined one, the '
      'arrow with the mouse on it', (tester) async {
    await show(tester, [hit]);
    library.add(
      Song.stream(youtubeId: 'abcdefghijk', title: 'Hit', author: 'Band'),
    );
    await tester.pump();
    expect(find.byIcon(Icons.favorite), findsNothing);
    final heart = find.byIcon(Icons.favorite_border);
    expect(heart, findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(heart));
    await tester.pump();
    expect(heart, findsNothing);
    expect(find.byIcon(LucideIcons300.download), findsOneWidget);
  });

  testWidgets('downloading shows a ring; clicking it cancels', (tester) async {
    await show(tester, [hit, other]);
    downloads.download(SongDownloads.linkFor(hit.youtubeId));
    downloads.download(SongDownloads.linkFor(other.youtubeId));
    await tester.pump();
    await tester.pump();

    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(ring.value, 0.5);
    expect(find.byTooltip('Queued · click to cancel'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel download'));
    expect(api.cancels.single.isCancelled, isTrue);

    await tester.tap(find.byTooltip('Queued · click to cancel'));
    await tester.pump();
    expect(downloads.statusOf(other.youtubeId), isNull);
    expect(find.byTooltip('Queued · click to cancel'), findsNothing);
  });

  testWidgets('clicking a result plays it by streaming, and its row is '
      'tinted', (tester) async {
    await show(tester, [hit, other, hit2]);
    await tester.runAsync(() async {
      await tester.tap(find.text('Other'));
      for (var i = 0; i < 50 && queue.played == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    final song = queue.played!.single;
    expect(song.youtubeId, other.youtubeId);
    expect(song.isStream, isTrue);
    expect(queue.from, (kind: 'Radio', name: 'Other'));
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(tiles.map((t) => t.selected), [true, false]);
    // Nothing was downloaded.
    expect(downloads.statusOf(hit.youtubeId), isNull);
  });

  testWidgets('the top result\'s play button plays it', (tester) async {
    await show(tester, [hit, other]);
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Play'));
      for (var i = 0; i < 50 && queue.played == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(queue.played!.single.youtubeId, hit.youtubeId);
  });

  testWidgets('a song in the library plays its file', (tester) async {
    await show(tester, [hit]);
    final mine = Song(
      id: 3,
      youtubeId: hit.youtubeId,
      title: 'Hit',
      author: 'Band',
      filePath: 'C:/music/hit.m4a',
    );
    library.add(mine);
    await tester.runAsync(() async {
      await tester.tap(find.text('Hit'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    expect(queue.played, [mine]);
  });

  testWidgets('the ⋮ menu: play next, add to queue, download, add to '
      'playlist', (tester) async {
    await show(tester, [hit]);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    for (final label in [
      'Play next',
      'Add to queue',
      'Download',
      'Add to playlist',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
