// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/shells/desktop/desktop_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Downloads that never finish, to see them in the list.
class _StuckApi extends DownloadService {
  @override
  Future<Never> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) => Completer<Never>().future;
}

void main() {
  late SettingsService settings;
  late SongDownloads downloads;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_top_bar_');
    await databaseFactory.setDatabasesPath(dir.path);
    settings = await SettingsService.open(await DatabaseService().database);
  });

  setUp(() => downloads = SongDownloads(_StuckApi(), LibraryModel(settings)));

  Future<void> show(
    WidgetTester tester, {
    VoidCallback? onBack,
    VoidCallback? onForward,
    VoidCallback? onImport,
    double width = 1200,
  }) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: downloads,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: DesktopTopBar(
              onBack: onBack,
              onForward: onForward,
              onImport: onImport ?? () {},
              search: const SizedBox(height: 36, child: Placeholder()),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the arrows walk the history when there is somewhere to go', (
    tester,
  ) async {
    var back = 0;
    await show(tester, onBack: () => back++);
    await tester.tap(find.byTooltip('Go back'));
    expect(back, 1);
    // Forward has nowhere to go: no tooltip, no action.
    expect(find.byTooltip('Go forward'), findsNothing);
  });

  testWidgets('the import button imports', (tester) async {
    var imported = 0;
    await show(tester, onImport: () => imported++);
    await tester.tap(find.byTooltip('Import local file'));
    expect(imported, 1);
  });

  testWidgets('the title shows when it fits, not on a narrow window', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Burbeat'), findsOneWidget);
    await show(tester, width: 720);
    expect(find.text('Burbeat'), findsNothing);
  });

  testWidgets('the downloads button shows while downloading, with the list', (
    tester,
  ) async {
    await show(tester);
    expect(find.byTooltip('Downloads'), findsNothing);

    downloads.download(
      SongDownloads.linkFor('aaaaaaaaaaa'),
      title: 'Hit',
      author: 'Band',
    );
    downloads.download(SongDownloads.linkFor('bbbbbbbbbbb'));
    await tester.pump();
    expect(find.byTooltip('Downloads'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byTooltip('Downloads'));
    await tester.pumpAndSettle();
    expect(find.text('Hit'), findsOneWidget);
    expect(find.text('0% · Band'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel download').last);
    await tester.pumpAndSettle();
    expect(find.text('Waiting'), findsNothing);
    expect(find.text('1'), findsOneWidget);

    // A click outside closes it.
    await tester.tapAt(const Offset(600, 400));
    await tester.pumpAndSettle();
    expect(find.text('Hit'), findsNothing);
    expect(find.byTooltip('Downloads'), findsOneWidget);
  });
}
