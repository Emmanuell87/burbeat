// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/playlist.dart';
import 'package:burbeat/core/platform/form_factor.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/playlists/data/playlist_covers.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/playlists/widgets/edit_playlist_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Covers without files or a picker.
class _FakeCovers extends PlaylistCovers {
  _FakeCovers();

  String? toPick;

  @override
  Future<String?> pick() async => toPick;

  @override
  Future<String> save(int playlistId, String source) async =>
      'covers/playlist_$playlistId.jpg';

  @override
  Future<void> delete(String? path) async {}
}

void main() {
  late DatabaseService db;
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_edit_details_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  late _FakeCovers covers;
  late PlaylistsModel model;
  late Playlist playlist;

  Future<void> open(WidgetTester tester) async {
    covers = _FakeCovers();
    model = PlaylistsModel(settings, db: db, covers: covers);
    await tester.runAsync(() async {
      await model.load();
      playlist = await model.create('Rock');
    });
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: model,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showEditPlaylistDetails(context, playlist),
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  /// Lets the database answer, then draws.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('on the phone: a page; the name is required, then saved', (
    tester,
  ) async {
    FormFactor.togglePreview();
    addTearDown(FormFactor.togglePreview);
    await open(tester);
    expect(find.byType(AlertDialog), findsNothing); // a page of its own
    expect(find.text('Edit details'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Rock'), '  ');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Give it a name'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Rock 90s');
    await tester.enterText(find.byType(TextField).last, 'Para el carro');
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Edit details'), findsNothing);
    expect(model.byId(playlist.id!)!.name, 'Rock 90s');
    expect(model.byId(playlist.id!)!.description, 'Para el carro');
  });

  testWidgets('on the desktop: a dialog; the cover picked is saved', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    covers.toPick = 'C:/pics/a.png';
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(
      model.byId(playlist.id!)!.coverPath,
      'covers/playlist_${playlist.id}.jpg',
    );

    // With a cover already: a menu, to go back to the songs' covers.
    playlist = model.byId(playlist.id!)!;
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Use the songs' covers"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(model.byId(playlist.id!)!.coverPath, isNull);
  });
}
