// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/playlists/widgets/playlist_detail_view.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A queue with nothing playing; the page only reads [current] here.
class _Queue extends ChangeNotifier implements QueueStateModel {
  @override
  Song? get current => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late DatabaseService db;
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_detail_view_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  testWidgets('numbered songs with their length, under the big name', (
    tester,
  ) async {
    final model = PlaylistsModel(settings, db: db);
    final QueueStateModel queue = _Queue();
    await tester.runAsync(() async {
      await model.load();
      final p = await model.create('Rock');
      await model.editDetails(
        p.id!,
        name: 'Rock',
        description: 'Para el carro',
      );
      model.setOpen(model.byId(p.id!), [
        Song(
          id: 1,
          youtubeId: 'aaaaaaaaaaa',
          title: 'Paper Boat',
          author: 'Lanterns',
          filePath: 'C:/none/a.m4a',
          duration: 295,
        ),
        Song(
          id: 2,
          youtubeId: 'bbbbbbbbbbb',
          title: 'Blue Door',
          author: 'The Postcards',
          filePath: 'C:/none/b.m4a',
          duration: 167,
        ),
      ]);
    });
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: model),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(
            body: PlaylistDetailView(scrollKey: ValueKey('list')),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Rock'), findsOneWidget);
    expect(find.text('Para el carro'), findsOneWidget);
    expect(find.text('2 songs · 8 min'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('4:55'), findsOneWidget);
    expect(find.text('2:47'), findsOneWidget);
    expect(find.text('Edit details'), findsOneWidget);
  });

  testWidgets('Add songs opens the library to pick from', (tester) async {
    final model = PlaylistsModel(settings, db: db);
    final library = LibraryModel(settings, db: db);
    final QueueStateModel queue = _Queue();
    late int id;
    await tester.runAsync(() async {
      await model.load();
      id = (await model.create('Gym')).id!;
      for (final (n, title) in [(1, 'Paper Boat'), (2, 'Harbor')]) {
        final song = Song(
          youtubeId: '${n * 11111111111}',
          title: title,
          author: 'Lanterns',
          filePath: 'C:/none/$n.opus',
          duration: 200,
        );
        library.add(song.copyWith(id: await db.insertSong(song)));
      }
      model.setOpen(model.byId(id), []);
    });
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: model),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(
            body: PlaylistDetailView(scrollKey: ValueKey('list')),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Add songs'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Gym'), findsOneWidget);
    expect(find.text('Paper Boat'), findsOneWidget);
    expect(find.text('Harbor'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'harb');
    await tester.pump();
    expect(find.text('Paper Boat'), findsNothing);

    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Add'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.byTooltip('In this playlist'), findsOneWidget);
    expect(model.openSongs.map((s) => s.title), ['Harbor']);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Gym'), findsNothing);
  });
}
