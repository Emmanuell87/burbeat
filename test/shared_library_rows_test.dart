import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/sync/data/sync_store.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:burbeat/features/sync/widgets/shared_library_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A PC that answers [local] requests as itself, others as unpaired.
http.Client pcServer({
  required bool local,
  List<String>? asked,
  bool devices = true,
}) => MockClient((req) async {
  asked?.add('${req.method} ${req.url.path}');
  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);
  final paired = req.headers['authorization'] == 'Bearer key1';
  return switch ((req.method, req.url.path)) {
    ('GET', '/pair/check') =>
      local || paired
          ? json({'device': local ? 'pc' : 'd1'})
          : json({'detail': 'no'}, 401),
    ('POST', '/pair/code') => json({'code': '482913', 'seconds': 300}),
    ('GET', '/pair/devices') => json([
      if (devices)
        {'id': 'd1', 'name': 'Phone', 'paired_at': 0, 'last_seen': 0},
    ]),
    ('POST', '/pair') =>
      jsonDecode(req.body)['code'] == '482913'
          ? json({'device': 'd1', 'key': 'key1'})
          : json({'detail': 'Wrong code. Check it on the PC.'}, 400),
    ('POST', '/library/sync') => json({
      'rev': 0,
      'songs': [],
      'playlists': [],
      'entries': [],
      'on_pc': [],
    }),
    _ => json({'detail': 'no'}, 404),
  };
});

void main() {
  late Directory dir;
  var n = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_shared_rows_');
  });

  Future<LibrarySync> syncFor(
    WidgetTester tester,
    http.Client client, {
    bool ownServer = false,
  }) async {
    late LibrarySync sync;
    await tester.runAsync(() async {
      final db = DatabaseService.at(p.join(dir.path, 'd${n++}.db'));
      final settings = await SettingsService.open(await db.database)
        ..ownServer = ownServer;
      sync = LibrarySync(
        settings: settings,
        library: LibraryModel(settings, db: db),
        playlists: PlaylistsModel(settings, db: db),
        store: SyncStore(db),
        client: client,
      );
      await sync.syncNow();
    });
    return sync;
  }

  Future<void> show(WidgetTester tester, LibrarySync sync) async {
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
    await tester.pump();
  }

  testWidgets('the PC shows a code and its devices', (tester) async {
    final sync = await syncFor(tester, pcServer(local: true));
    expect(sync.role, SyncRole.pc);
    await show(tester, sync);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('Pair a phone'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget); // a device is paired

    await tester.tap(find.text('Show code'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('482 913'), findsOneWidget);
    expect(find.text('New code'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // stops the countdown
  });

  testWidgets('no Sync now on the PC until a device is paired', (tester) async {
    final sync = await syncFor(tester, pcServer(local: true, devices: false));
    await show(tester, sync);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('No devices paired yet'), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
  });

  testWidgets('a phone with its own server asks nobody until it\'s paired, '
      'with the PC\'s address', (tester) async {
    final asked = <String>[];
    final sync = await syncFor(
      tester,
      pcServer(local: false, asked: asked),
      ownServer: true,
    );
    final settings = sync.settingsForTest;
    expect((sync.role, sync.isOn, sync.pcAway), (SyncRole.off, false, false));
    expect(settings.pcUrl, isNull);
    expect(asked, isEmpty);
    await show(tester, sync);
    final address = find.byType(TextField).first;
    final code = find.byType(TextField).last;

    await tester.enterText(code, '482913');
    await tester.enterText(address, 'my pc');
    await tester.tap(find.text('Pair'));
    await tester.pump();
    expect(find.textContaining("That's not an address"), findsOneWidget);
    expect(asked, isEmpty);

    await tester.enterText(address, '100.64.0.5');
    await tester.runAsync(() async {
      await tester.tap(find.text('Pair'));
      for (var i = 0; i < 100 && sync.role != SyncRole.paired; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pump();
    expect(sync.role, SyncRole.paired);
    // The PC is only for the library: the music still comes from the phone.
    expect(settings.pcUrl, 'http://100.64.0.5:43817');
    expect(settings.apiUrl, 'http://127.0.0.1:43817');

    // Another address, in its row.
    expect(find.text('100.64.0.5:43817'), findsOneWidget);
    await tester.tap(find.text("PC's address"));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '192.168.1.20');
    await tester.tap(find.text('Save'));
    // The database needs real time, and what follows it a frame: in turns.
    final changed = find.text('192.168.1.20:43817');
    for (var i = 0; i < 100 && changed.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(settings.pcUrl, 'http://192.168.1.20:43817');
    expect(changed, findsOneWidget);
    expect(sync.role, SyncRole.paired);
  });

  testWidgets('a phone pairs with the code', (tester) async {
    final sync = await syncFor(tester, pcServer(local: false));
    expect(sync.role, SyncRole.off);
    await show(tester, sync);
    expect(find.text('Pair with your PC'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('Pair'));
    await tester.pump();
    expect(find.text('Enter the 6 digits the PC shows.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '111 111');
    await tester.runAsync(() async {
      await tester.tap(find.text('Pair'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.textContaining("That code isn't right"), findsOneWidget);

    await tester.enterText(find.byType(TextField), '482 913');
    await tester.runAsync(() async {
      await tester.tap(find.text('Pair'));
      // Wait for the pairing itself (up to 5 s), not a fixed time.
      for (var i = 0; i < 100 && sync.role != SyncRole.paired; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pump();
    expect(sync.role, SyncRole.paired);
    expect(find.text('Recent from the PC'), findsOneWidget);
    expect(find.text('Unpair this device'), findsOneWidget);
  });
}
