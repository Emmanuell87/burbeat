// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/platform/device_info.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/sync/data/sync_store.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:burbeat/features/sync/widgets/device_row.dart';
import 'package:burbeat/features/sync/widgets/shared_library_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A PC with one paired phone that has told it about itself.
class FakeServer {
  FakeServer({required this.local});

  final bool local;
  String phoneName = 'Phone';
  final sent = <Map<String, dynamic>>[];
  final now = DateTime.now().millisecondsSinceEpoch;

  late final client = MockClient((req) async {
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status);
    return switch ((req.method, req.url.path)) {
      ('GET', '/pair/check') =>
        local
            ? json({'device': 'pc'})
            : json({
                'device': 'd1',
                'me': {'id': 'd1', 'name': phoneName, 'paired_at': now},
                'pc': {
                  'last_sync': now,
                  'info': {
                    'model': 'Desk',
                    'os': 'Windows 11 Pro',
                    'app': 'Burbeat 1.0.0',
                    'songs': 44,
                    'downloaded': 44,
                    'downloaded_bytes': 3 << 30,
                  },
                },
              }),
      ('GET', '/pair/devices') => json([
        {
          'id': 'd1',
          'name': phoneName,
          'paired_at': now,
          'last_seen': now,
          'last_sync': now,
          'address': '100.64.0.5',
          'info': {
            'model': 'Samsung SM-A546E',
            'os': 'Android 14',
            'app': 'Burbeat 1.0.0',
            'songs': 44,
            'downloaded': 38,
            'downloaded_bytes': 2 << 30,
            'recent': 6,
            'recent_bytes': 210 << 20,
          },
        },
      ]),
      ('PATCH', '/pair/devices/d1') => () {
        phoneName = jsonDecode(req.body)['name'] as String;
        return json({'ok': true});
      }(),
      ('POST', '/library/sync') => () {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return json({
          'rev': 0,
          'songs': [],
          'playlists': [],
          'entries': [],
          'on_pc': [],
        });
      }(),
      _ => json({'detail': 'no'}, 404),
    };
  });
}

void main() {
  late Directory dir;
  var n = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_device_details_');
  });

  Future<LibrarySync> syncFor(WidgetTester tester, FakeServer server) async {
    late LibrarySync sync;
    await tester.runAsync(() async {
      final db = DatabaseService.at(p.join(dir.path, 'd${n++}.db'));
      final settings = await SettingsService.open(await db.database);
      if (!server.local) await settings.setSyncKey('key1');
      sync = LibrarySync(
        settings: settings,
        library: LibraryModel(settings, db: db),
        playlists: PlaylistsModel(settings, db: db),
        store: SyncStore(db),
        client: server.client,
      );
      await sync.syncNow();
    });
    return sync;
  }

  Future<void> show(WidgetTester tester, LibrarySync sync) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: sync),
          Provider<SettingsService>.value(value: sync.settingsForTest),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(
            body: SingleChildScrollView(child: SharedLibraryRows()),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  testWidgets('the PC opens a phone to see its details and renames it', (
    tester,
  ) async {
    final server = FakeServer(local: true);
    final sync = await syncFor(tester, server);
    await show(tester, sync);
    expect(find.text('Connected now'), findsOneWidget);
    expect(find.text('Samsung SM-A546E · Android 14'), findsNothing);

    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(find.text('Samsung SM-A546E · Android 14'), findsOneWidget);
    expect(find.text('Tailscale · 100.64.0.5'), findsOneWidget);
    expect(find.text('38 of 44 songs · 2.0 GB'), findsOneWidget);
    expect(find.text('6 songs · 210 MB'), findsOneWidget);

    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mi cel');
    await tester.tap(find.text('Save'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(server.phoneName, 'Mi cel');
    expect(find.text('Mi cel'), findsOneWidget);

    // The PC told the server about itself on its sync.
    final info = server.sent.last['info'] as Map;
    expect(info['downloaded'], 0);
    expect(info.containsKey('recent'), isFalse); // a phone's thing
  });

  testWidgets('a paired phone opens the PC to see its details', (tester) async {
    final server = FakeServer(local: false);
    final sync = await syncFor(tester, server);
    expect(sync.role, SyncRole.paired);
    await show(tester, sync);
    expect(find.text('Desk'), findsOneWidget);

    await tester.tap(find.text('Desk'));
    await tester.pumpAndSettle();
    expect(find.text('Desk · Windows 11 Pro'), findsOneWidget);
    expect(find.text('44 of 44 songs · 3.0 GB'), findsOneWidget);
    expect(find.text('Burbeat 1.0.0'), findsOneWidget);

    final info = server.sent.last['info'] as Map;
    expect(info['recent'], 0);
  });

  test('names and labels', () {
    expect(modelName('samsung', 'SM-A546E'), 'Samsung SM-A546E');
    expect(modelName('Google', 'Google Pixel 8'), 'Google Pixel 8');
    expect(
      systemName('windows', '"Windows 10 Pro" 10.0 (Build 26300)'),
      'Windows 11 Pro',
    );
    expect(
      systemName('windows', '"Windows 10 Pro" 10.0 (Build 19045)'),
      'Windows 10 Pro',
    );
    expect(connectionLabel('192.168.1.20'), '192.168.1.20');
    expect(connectionLabel('100.64.0.5'), 'Tailscale · 100.64.0.5');
    expect(dateLabel(DateTime(2026, 12, 18, 4, 38)), '18 Dec 2026, 4:38 a.m.');
    expect(dateLabel(DateTime(2026, 12, 18, 12, 5)), '18 Dec 2026, 12:05 p.m.');
  });
}
