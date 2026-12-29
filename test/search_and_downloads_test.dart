// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/l10n/language.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/network/youtube_refusal.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/search/state/search_model.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/widgets/downloads_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The API and file picker, scripted by each test. Downloads wait until the
/// test finishes them ([finish]), so the queue can be watched.
class FakeApi extends DownloadService {
  Future<List<SearchResult>> Function(String query) onSearch = (_) async => [];
  final started = <String>[];
  final _pending = <String, Completer<Song>>{};
  final cancels = <String, DownloadCancel>{};
  final progressOf = <String, void Function(double)>{};
  ({String srcPath, String suggestedTitle})? picked;
  Object? saveError;

  @override
  Future<List<SearchResult>> searchYoutube(String query) => onSearch(query);

  /// What /song/{id} answers (a pasted link's song); null: none.
  Future<SearchResult?> Function(String id) onSongOfLink = (_) async => null;
  final linksAsked = <String>[];

  @override
  Future<SearchResult?> songOfLink(String videoId) {
    linksAsked.add(videoId);
    return onSongOfLink(videoId);
  }

  @override
  Future<List<String>> suggest(String query) async => [];

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) {
    final id = Uri.parse(url).queryParameters['v']!;
    started.add(id);
    cancels[id] = cancel!;
    progressOf[id] = onProgress!;
    final done = Completer<Song>();
    _pending[id] = done;
    return done.future;
  }

  /// Ends [id]'s download: with the song, or with [error].
  void finish(String id, {Object? error}) {
    final done = _pending.remove(id)!;
    if (error != null) {
      done.completeError(error);
    } else if (cancels[id]!.isCancelled) {
      done.completeError(DownloadCancelledException());
    } else {
      done.complete(song(id, 'Song $id'));
    }
  }

  @override
  Future<({String srcPath, String suggestedTitle})?> pickLocalFile() async =>
      picked;

  @override
  Future<Song> saveLocalFile(
    String srcPath,
    String title,
    String author,
  ) async {
    if (saveError != null) throw saveError!;
    return song('song_9999', title);
  }
}

Song song(String id, String title) =>
    Song(youtubeId: id, title: title, author: 'A', filePath: 'C:/m/$id.m4a');

const result = SearchResult(
  youtubeId: 'abcdefghijk',
  title: 'Hit',
  author: 'Band',
  duration: 200,
);

String link(String id) => SongDownloads.linkFor(id);

/// Lets queued futures and microtasks run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_search_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    settings = await SettingsService.open(await DatabaseService().database);
  });

  group('SearchModel', () {
    late FakeApi api;
    late AppNavigator nav;
    late SearchModel search;

    setUp(() {
      api = FakeApi();
      nav = AppNavigator();
      search = SearchModel(api: api, settings: settings, nav: nav);
    });

    tearDown(() => search.dispose());

    test('a search goes to its results and keeps them on the visit', () async {
      api.onSearch = (_) async => [result];
      final running = search.search('hit');
      expect(nav.current.route, AppRoute.search);
      expect(nav.current.searchQuery, 'hit');
      expect(search.isSearching, isTrue);
      await running;
      expect(search.isSearching, isFalse);
      expect(nav.current.searchResults, [result]);
      expect(search.history.items.first, 'hit');
    });

    test('the same search again refreshes the visit, adds none', () async {
      api.onSearch = (_) async => [result];
      await search.search('hit');
      final visit = nav.current;
      await search.search('hit');
      expect(nav.current, same(visit));
      expect(nav.canGoBack, isTrue); // only the library before it
      nav.back();
      expect(nav.canGoBack, isFalse);
    });

    test('a failed search throws and leaves no results', () async {
      api.onSearch = (_) async => throw Exception('offline');
      await expectLater(search.search('hit'), throwsException);
      expect(nav.current.searchResults, isEmpty);
      expect(search.isSearching, isFalse);
    });

    test('a pasted link shows its song, the only result, and isn\'t '
        'remembered', () async {
      api.onSongOfLink = (id) async => id == 'abcdefghijk' ? result : null;
      api.onSearch = (_) async => fail('a link is not searched for');
      const pasted = 'https://music.youtube.com/watch?v=abcdefghijk&list=x';
      await search.search(pasted);
      expect(nav.current.route, AppRoute.search);
      expect(nav.current.searchQuery, pasted);
      expect(nav.current.searchResults, [result]);
      expect(search.history.items, isNot(contains(pasted)));
    });

    test('a link to no single song: no results, YouTube not asked', () async {
      await search.search('https://www.youtube.com/playlist?list=PLx');
      expect(nav.current.searchResults, isEmpty);
      expect(api.linksAsked, isEmpty);
      // One YouTube doesn't have (or can't play).
      await search.search('youtu.be/zzzzzzzzzzz');
      expect(nav.current.searchResults, isEmpty);
      expect(api.linksAsked, ['zzzzzzzzzzz']);
    });

    test('links are not searches', () {
      expect(SearchModel.looksLikeLink('https://youtu.be/abc'), isTrue);
      expect(SearchModel.looksLikeLink('music.youtube.com/watch?v=x'), isTrue);
      expect(SearchModel.looksLikeLink('lanterns'), isFalse);
    });
  });

  group('SongDownloads queue', () {
    late FakeApi api;
    late LibraryModel library;
    late SongDownloads downloads;

    setUp(() {
      api = FakeApi();
      library = LibraryModel(settings);
      downloads = SongDownloads(api, library);
    });

    test('a download from a bare link shows its song once looked up', () async {
      api.onSongOfLink = (id) async => SearchResult(
        youtubeId: id,
        title: 'One Day',
        author: 'A channel',
        duration: 149,
        thumbnailUrl: 'https://i.ytimg.com/vi/$id/hq720.jpg',
      );
      final done = downloads.download(link('aaaaaaaaaaa'));
      await settle();
      expect(downloads.items.single.title, 'One Day');
      expect(downloads.items.single.author, 'A channel');
      expect(downloads.items.single.artUrl, contains('hq720'));
      api.finish('aaaaaaaaaaa');
      await done;
    });

    test('one named by its search result isn\'t looked up', () async {
      final done = downloads.download(
        link('aaaaaaaaaaa'),
        title: 'Hit',
        author: 'Band',
      );
      await settle();
      expect(api.linksAsked, isEmpty);
      expect(downloads.items.single.title, 'Hit');
      api.finish('aaaaaaaaaaa');
      await done;
    });

    test('a download adds the song to the library', () async {
      final done = downloads.download(link('aaaaaaaaaaa'));
      await settle();
      expect(downloads.statusOf('aaaaaaaaaaa'), DownloadStatus.downloading);
      api.finish('aaaaaaaaaaa');
      expect(await done, 'Download completed.');
      expect(library.songs.single.youtubeId, 'aaaaaaaaaaa');
      expect(downloads.statusOf('aaaaaaaaaaa'), isNull);
      expect(downloads.isBusy, isFalse);
    });

    test('several downloads queue and go one at a time, in order', () async {
      final a = downloads.download(link('aaaaaaaaaaa'));
      final b = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      expect(api.started, ['aaaaaaaaaaa']);
      expect(downloads.statusOf('bbbbbbbbbbb'), DownloadStatus.queued);
      api.finish('aaaaaaaaaaa');
      await a;
      await settle();
      expect(api.started, ['aaaaaaaaaaa', 'bbbbbbbbbbb']);
      expect(downloads.statusOf('bbbbbbbbbbb'), DownloadStatus.downloading);
      api.finish('bbbbbbbbbbb');
      await b;
      expect(library.songs, hasLength(2));
    });

    test("a restore's downloads aren't counted, unless asked for", () async {
      final a = downloads.download(link('aaaaaaaaaaa'), quiet: true);
      final b = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      expect(downloads.isBusy, isTrue);
      expect(downloads.count, 1);
      downloads.download(link('aaaaaaaaaaa'));
      expect(downloads.count, 2);
      api.finish('aaaaaaaaaaa');
      await a;
      await settle();
      api.finish('bbbbbbbbbbb');
      await b;
      expect(downloads.count, 0);
    });

    test('a song in the library is not downloaded again', () async {
      library.add(song('aaaaaaaaaaa', 'Mine'));
      expect(
        await downloads.download(link('aaaaaaaaaaa')),
        'This song is already in your library.',
      );
      expect(api.started, isEmpty);
    });

    test(
      'one kept without its file gets it, and stays the same song',
      () async {
        library.add(
          Song.stream(youtubeId: 'aaaaaaaaaaa', title: 'M', author: 'A'),
        );
        // A restore's have nothing to do.
        expect(
          await downloads.download(link('aaaaaaaaaaa'), quiet: true),
          'This song is already in your library.',
        );
        final done = downloads.download(link('aaaaaaaaaaa'));
        await settle();
        expect(downloads.statusOf('aaaaaaaaaaa'), DownloadStatus.downloading);
        expect(downloads.count, 1);
        api.finish('aaaaaaaaaaa');
        expect(await done, 'Download completed.');
        expect(library.songs.single.title, 'M');
        expect(library.songs.single.isStream, isFalse);
      },
    );

    test('kept, it comes from the PC if it is there', () async {
      final asked = <String>[];
      var there = true;
      downloads = SongDownloads(
        api,
        library,
        copy: (s) async {
          asked.add(s.youtubeId);
          if (there) await library.replaceFile(s.youtubeId, 'pc.opus');
          return there;
        },
      );
      library
        ..add(Song.stream(youtubeId: 'aaaaaaaaaaa', title: 'M', author: 'A'))
        ..add(Song.stream(youtubeId: 'bbbbbbbbbbb', title: 'N', author: 'A'));
      expect(
        await downloads.download(link('aaaaaaaaaaa')),
        'Download completed.',
      );
      expect(library.find('aaaaaaaaaaa')!.filePath, endsWith('pc.opus'));
      expect(api.started, isEmpty);

      there = false;
      final other = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      expect(api.started, ['bbbbbbbbbbb']);
      api.finish('bbbbbbbbbbb');
      await other;
      expect(asked, ['aaaaaaaaaaa', 'bbbbbbbbbbb']);
      // One that isn't in the library isn't asked for.
      final fresh = downloads.download(link('ccccccccccc'));
      await settle();
      api.finish('ccccccccccc');
      await fresh;
      expect(asked, hasLength(2));
    });

    test('one whose file came while it waited is not downloaded', () async {
      final a = downloads.download(link('aaaaaaaaaaa'));
      final b = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      library.add(song('bbbbbbbbbbb', 'Mine'));
      api.finish('aaaaaaaaaaa');
      await a;
      expect(await b, 'This song is already in your library.');
      expect(api.started, ['aaaaaaaaaaa']);
      expect(downloads.failed('bbbbbbbbbbb'), isFalse);
    });

    test('a failed one is known until it is tried again; not cancelled '
        'ones', () async {
      final a = downloads.download(link('aaaaaaaaaaa'));
      await settle();
      api.finish('aaaaaaaaaaa', error: Exception('no'));
      await a;
      expect(downloads.failed('aaaaaaaaaaa'), isTrue);
      final again = downloads.download(link('aaaaaaaaaaa'));
      expect(downloads.failed('aaaaaaaaaaa'), isFalse);
      await settle();
      downloads.cancel('aaaaaaaaaaa');
      api.finish('aaaaaaaaaaa');
      await again;
      expect(downloads.failed('aaaaaaaaaaa'), isFalse);
    });

    test('asking twice for the same song queues it once', () async {
      final first = downloads.download(link('aaaaaaaaaaa'));
      final again = downloads.download(link('aaaaaaaaaaa'));
      await settle();
      api.finish('aaaaaaaaaaa');
      expect(await first, 'Download completed.');
      expect(await again, 'Download completed.');
      expect(api.started, ['aaaaaaaaaaa']);
    });

    test('cancelling a queued song takes it out; the rest go on', () async {
      final a = downloads.download(link('aaaaaaaaaaa'));
      final b = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      downloads.cancel('bbbbbbbbbbb');
      expect(await b, 'Download cancelled.');
      expect(downloads.statusOf('bbbbbbbbbbb'), isNull);
      api.finish('aaaaaaaaaaa');
      await a;
      await settle();
      expect(api.started, ['aaaaaaaaaaa']);
    });

    test(
      'cancelling the song downloading stops it and starts the next',
      () async {
        final a = downloads.download(link('aaaaaaaaaaa'));
        final b = downloads.download(link('bbbbbbbbbbb'));
        await settle();
        downloads.cancel('aaaaaaaaaaa');
        expect(api.cancels['aaaaaaaaaaa']!.isCancelled, isTrue);
        api.finish('aaaaaaaaaaa');
        expect(await a, 'Download cancelled.');
        expect(library.songs, isEmpty);
        await settle();
        expect(downloads.statusOf('bbbbbbbbbbb'), DownloadStatus.downloading);
        api.finish('bbbbbbbbbbb');
        await b;
      },
    );

    test('progress shows in whole percents', () async {
      var notified = 0;
      final a = downloads.download(link('aaaaaaaaaaa'));
      await settle();
      downloads.addListener(() => notified++);
      api.progressOf['aaaaaaaaaaa']!(0.005); // under 1%: no redraw
      expect(notified, 0);
      api.progressOf['aaaaaaaaaaa']!(0.4);
      expect(downloads.progressOf('aaaaaaaaaaa'), 0.4);
      expect(notified, 1);
      api.finish('aaaaaaaaaaa');
      await a;
    });

    test('download failures become messages, nothing is added', () async {
      Future<String> failWith(Object error) async {
        final done = downloads.download(link('aaaaaaaaaaa'));
        await settle();
        api.finish('aaaaaaaaaaa', error: error);
        return done;
      }

      expect(
        await failWith(DuplicateSongException('x')),
        'This song is already in your library.',
      );
      expect(
        await failWith(Exception('boom')),
        startsWith("Couldn't download"),
      );
      expect(library.songs, isEmpty);
    });

    test('a block by YouTube ends the ones waiting too', () async {
      final all = [
        for (final id in ['aaaaaaaaaaa', 'bbbbbbbbbbb', 'ccccccccccc'])
          downloads.download(link(id)),
      ];
      await settle();
      api.finish(
        'aaaaaaaaaaa',
        error: const YoutubeRefusedException(YoutubeRefusal.blocked),
      );
      expect(await Future.wait(all), List.filled(3, tr.youtubeBlocked));
      expect(api.started, ['aaaaaaaaaaa']); // YouTube wasn't asked again
      expect(downloads.stopped, YoutubeRefusal.blocked);

      // The next one is tried as always, and it lifts the block.
      final next = downloads.download(link('ddddddddddd'));
      await settle();
      api.finish('ddddddddddd');
      await next;
      expect(downloads.stopped, isNull);
    });

    test('a refused song ends alone, saying why', () async {
      final a = downloads.download(link('aaaaaaaaaaa'), title: 'One');
      final b = downloads.download(link('bbbbbbbbbbb'));
      await settle();
      api.finish(
        'aaaaaaaaaaa',
        error: const YoutubeRefusedException(YoutubeRefusal.age),
      );
      expect(await a, tr.songForAdults('"One"'));
      await settle();
      api.finish('bbbbbbbbbbb');
      expect(await b, tr.downloadCompleted);
    });

    test('a link to something that is not a song is refused at once', () async {
      expect(
        await downloads.download('https://youtube.com/playlist?list=x'),
        startsWith('Only links'),
      );
      expect(api.started, isEmpty);
    });

    test('the link for a search result', () {
      expect(
        link(result.youtubeId),
        'https://music.youtube.com/watch?v=abcdefghijk',
      );
    });

    test('importing asks for the title, then adds the song', () async {
      api.picked = (srcPath: 'C:/x.mp3', suggestedTitle: 'x');
      String? asked;
      final message = await downloads.importFile((title) async {
        asked = title;
        return (title: 'Mine', author: '');
      });
      expect(asked, 'x');
      expect(message, 'Imported "Mine".');
      expect(library.songs.single.title, 'Mine');
    });

    test('cancelling the picker or the dialog adds nothing', () async {
      api.picked = null;
      expect(await downloads.importFile((_) async => null), isNull);
      api.picked = (srcPath: 'C:/x.mp3', suggestedTitle: 'x');
      expect(await downloads.importFile((_) async => null), isNull);
      expect(library.songs, isEmpty);
    });

    test('a duplicate file becomes a message', () async {
      api.picked = (srcPath: 'C:/x.mp3', suggestedTitle: 'x');
      api.saveError = DuplicateSongException('x');
      expect(
        await downloads.importFile((t) async => (title: t, author: '')),
        'This file is already in your library.',
      );
    });
  });

  group('DownloadService', () {
    test('a song already in the database is refused before the API', () async {
      final db = DatabaseService();
      await db.insertSong(song('ccccccccccc', 'Had it'));
      // No API runs in tests: getting past the check would fail differently.
      await expectLater(
        DownloadService().download(link('ccccccccccc')),
        throwsA(isA<DuplicateSongException>()),
      );
    });

    test('links that are not a single song are refused', () async {
      await expectLater(
        DownloadService().download('https://youtube.com/playlist?list=x'),
        throwsA(isA<UnsupportedLinkException>()),
      );
    });

    test('a cancel asked before the job exists stops it right away', () async {
      final cancel = DownloadCancel()..cancel();
      await expectLater(
        DownloadService().download(link('ddddddddddd'), cancel: cancel),
        throwsA(isA<DownloadCancelledException>()),
      );
    });

    test('a download keeps the extension the server gives it', () {
      String ext(String? h) => DownloadService.audioExtensionOf(h);
      expect(ext('attachment; filename="abc.opus"'), 'opus');
      expect(ext('attachment; filename="abc.M4A"'), 'm4a');
      // Servers before Opus downloads, and anything unknown: m4a.
      expect(ext(null), 'm4a');
      expect(ext('attachment; filename="abc.exe"'), 'm4a');
    });
  });

  group('downloads list', () {
    late FakeApi api;
    late SongDownloads downloads;

    setUp(() {
      api = FakeApi();
      downloads = SongDownloads(api, LibraryModel(settings));
    });

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: downloads,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: DownloadsRow()),
        ),
      ),
    );

    testWidgets('the row shows only while the user downloads', (tester) async {
      await pump(tester);
      expect(find.byType(InkWell), findsNothing);

      downloads.download(link('aaaaaaaaaaa'), quiet: true); // a restore's
      await tester.pump();
      expect(find.textContaining('Downloading'), findsNothing);

      downloads.download(link('bbbbbbbbbbb'), title: 'Hit', author: 'Band');
      downloads.download(link('ccccccccccc'));
      await tester.pump();
      expect(find.text('Downloading 2 songs'), findsOneWidget);
      api.finish('aaaaaaaaaaa');
      await tester.pump();
      await tester.pump();
      api.progressOf['bbbbbbbbbbb']!(0.45);
      await tester.pump();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.45,
      );
      api.finish('bbbbbbbbbbb');
      await tester.pump();
      await tester.pump();
      api.finish('ccccccccccc');
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Downloading'), findsNothing);
    });

    testWidgets('the list shows each one, cancels, and closes when empty', (
      tester,
    ) async {
      await pump(tester);
      downloads.download(link('aaaaaaaaaaa'), title: 'Hit', author: 'Band');
      downloads.download(link('bbbbbbbbbbb'));
      await tester.pump();
      api.progressOf['aaaaaaaaaaa']!(0.45);
      await tester.pump();

      await tester.tap(find.text('Downloading 2 songs'));
      await tester.pumpAndSettle();
      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('Hit'), findsOneWidget);
      expect(find.text('45% · Band'), findsOneWidget);
      expect(find.text('Song from a link'), findsOneWidget);
      expect(find.text('Waiting'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel download').last);
      await tester.pump();
      expect(find.text('Song from a link'), findsNothing);
      expect(find.text('Downloading 1 song'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel download'));
      api.finish('aaaaaaaaaaa');
      await tester.pumpAndSettle();
      expect(find.text('Downloads'), findsNothing);
    });
  });
}
