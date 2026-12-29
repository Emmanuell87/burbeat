// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/queue/widgets/queue_item_tile.widget.dart';
import 'package:burbeat/features/queue/widgets/queue_now_playing_tile.dart';
import 'package:flutter/gestures.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A download that never ends; remembers what was asked for.
class _Api extends DownloadService {
  final urls = <String>[];

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) {
    urls.add(url);
    return Completer<Song>().future;
  }
}

void main() {
  final streamed = Song.stream(
    youtubeId: 'radioradio1',
    title: 'From the radio',
    author: 'Band',
  );

  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_queue_dl_');
    await databaseFactory.setDatabasesPath(dir.path);
    settings = await SettingsService.open(await DatabaseService().database);
  });

  late LibraryModel library;
  late _Api api;
  late SongDownloads downloads;

  /// A queue row of [song], on a phone (long press opens its sheet); or
  /// [row] instead.
  Future<void> show(WidgetTester tester, Song song, {Widget? row}) {
    library = LibraryModel(settings);
    api = _Api();
    downloads = SongDownloads(api, library);
    return tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: downloads),
          Provider.value(value: StreamSongs(settings: null, library: library)),
        ],
        child: MaterialApp(
          theme: AppTheme.theme.copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body:
                row ??
                QueueItemTile(
                  song: song,
                  isCurrent: false,
                  reorderIndex: 0,
                  onTap: () {},
                  onRemove: () {},
                ),
          ),
        ),
      ),
    );
  }

  Future<void> openSheet(WidgetTester tester, Song song) async {
    await tester.longPress(find.text(song.title));
    await tester.pumpAndSettle();
  }

  testWidgets('a song of the queue heard by streaming can be downloaded', (
    tester,
  ) async {
    await show(tester, streamed);
    await openSheet(tester, streamed);
    await tester.runAsync(() async {
      await tester.tap(find.text('Download'));
      for (var i = 0; i < 50 && api.urls.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(api.urls, [SongDownloads.linkFor('radioradio1')]);
  });

  testWidgets('not one already in the library', (tester) async {
    final mine = Song(
      id: 1,
      youtubeId: 'mineminemin',
      title: 'Mine',
      author: 'Me',
      filePath: 'C:/music/mine.m4a',
    );
    await show(tester, mine);
    await openSheet(tester, mine);
    expect(find.text('Download'), findsNothing);
    expect(find.text('Remove from queue'), findsOneWidget);
  });

  testWidgets('nor a streamed one downloaded meanwhile', (tester) async {
    await show(tester, streamed);
    library.add(streamed.copyWith(id: 2, filePath: 'C:/music/r.m4a'));
    await openSheet(tester, streamed);
    expect(find.text('Download'), findsNothing);
  });

  testWidgets('the song playing, too (desktop: its ··· menu)', (tester) async {
    await show(
      tester,
      streamed,
      row: NowPlayingTile(song: streamed, onPlayNext: () {}),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text(streamed.title)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Up Next'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var i = 0; i < 50 && api.urls.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(api.urls, [SongDownloads.linkFor('radioradio1')]);
  });

  testWidgets('the downloads list shows its saved cover (after a restart '
      'its web address is gone)', (tester) async {
    final withCover = streamed.copyWith(
      thumbnailUrl: 'C:/cache/stream_covers/radioradio1.hq.jpg',
    );
    await show(tester, withCover);
    await openSheet(tester, withCover);
    await tester.runAsync(() async {
      await tester.tap(find.text('Download'));
      for (var i = 0; i < 50 && api.urls.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(
      downloads.items.single.artUrl,
      'C:/cache/stream_covers/radioradio1.hq.jpg',
    );
  });

  testWidgets('it can be kept in the library without downloading it, and '
      'downloaded after', (tester) async {
    await show(tester, streamed);
    await openSheet(tester, streamed);
    await tester.runAsync(() async {
      await tester.tap(find.text('Add to library'));
      for (var i = 0; i < 100 && !library.has('radioradio1'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(api.urls, isEmpty);
    final kept = library.find('radioradio1')!;
    expect(kept.id, isNotNull);
    expect(kept.isStream, isTrue);
    expect(kept.title, 'From the radio');

    await openSheet(tester, streamed);
    expect(find.text('Add to library'), findsNothing);
    expect(find.text('Download'), findsOneWidget);
    await tester.runAsync(() => library.deleteFromDisk(kept));
  });
}
