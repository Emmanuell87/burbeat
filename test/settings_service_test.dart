// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/database/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  });

  tearDown(() => db.close());

  test('values of every type survive reopening the database', () async {
    final a = await SettingsService.open(db);
    await a.setVolume(0.4);
    await a.setLastPositionMs(61234);
    await a.setSidebarExpanded(false);
    await a.setQueueWidth(300);
    await a.setLibrarySort('title', ascending: true);
    await a.setSearchHistory(['zoe', 'room nine']);
    await a.setQueueSnapshot('{"baseIndex":2}');

    final b = await SettingsService.open(db);
    expect(b.volume, 0.4);
    expect(b.lastPositionMs, 61234);
    expect(b.sidebarExpanded, isFalse);
    expect(b.queueWidth, 300.0);
    expect(b.librarySort, 'title');
    expect(b.librarySortAscending, isTrue);
    expect(b.searchHistory, ['zoe', 'room nine']);
    expect(b.queueSnapshot, '{"baseIndex":2}');
  });

  test('defaults when nothing was saved', () async {
    final s = await SettingsService.open(db);
    expect(s.volume, 1.0);
    expect(s.lastPositionMs, 0);
    expect(s.sidebarExpanded, isNull);
    expect(s.searchHistory, isEmpty);
    expect(s.queueSnapshot, isNull);
  });

  test(
    "a saved address on the old port moves to the server's new one",
    () async {
      final a = await SettingsService.open(db);
      await a.setApiUrl('http://100.64.0.5:8000');
      final b = await SettingsService.open(db);
      expect(b.apiUrl, 'http://100.64.0.5:43817');
      expect(
        (await SettingsService.open(db)).apiUrl,
        'http://100.64.0.5:43817',
      );

      await b.setApiUrl('http://100.64.0.5:9123'); // typed by hand: kept
      final phone = await SettingsService.open(db);
      expect(phone.apiUrl, 'http://100.64.0.5:9123');
      expect(phone.pcUrl, 'http://100.64.0.5:9123');
      // The app now brings a server: the music comes from it, and the PC
      // typed before is still the one to share the library with.
      await phone.setSyncKey('k');
      phone.ownServer = true;
      expect(phone.apiUrl, 'http://127.0.0.1:43817');
      expect(phone.pcUrl, 'http://100.64.0.5:9123');
      expect(phone.syncKey, 'k');
      // None was typed: no PC.
      expect((SettingsService.inMemory()..ownServer = true).pcUrl, isNull);
    },
  );

  test('null removes a value', () async {
    final a = await SettingsService.open(db);
    await a.setQueueSnapshot('{}');
    await a.setQueueSnapshot(null);
    expect((await SettingsService.open(db)).queueSnapshot, isNull);
  });

  test('imports the old SharedPreferences values once', () async {
    var reads = 0;
    Future<Map<String, Object>?> legacy() async {
      reads++;
      return {
        'settings.volume': 0.25,
        'search.history': ['old query'],
        'queue.snapshot.v2': '{"baseIndex":1}',
      };
    }

    final a = await SettingsService.open(db, legacy: legacy);
    expect(a.volume, 0.25);
    expect(a.searchHistory, ['old query']);
    expect(a.queueSnapshot, '{"baseIndex":1}');

    // Later changes win; the old values aren't read again.
    await a.setVolume(0.9);
    final b = await SettingsService.open(db, legacy: legacy);
    expect(b.volume, 0.9);
    expect(reads, 1);
  });

  test('unreadable old preferences: starts fresh, never retries', () async {
    var reads = 0;
    Future<Map<String, Object>?> corrupted() async {
      reads++;
      return null;
    }

    final a = await SettingsService.open(db, legacy: corrupted);
    expect(a.volume, 1.0);
    await SettingsService.open(db, legacy: corrupted);
    expect(reads, 1);
  });

  test('a stored value that is not valid JSON is dropped, not fatal', () async {
    await SettingsService.createSchema(db);
    await db.insert('settings', {'key': 'settings.volume', 'value': '{oops'});
    await db.insert('settings', {'key': 'library.sort', 'value': '"artist"'});
    final s = await SettingsService.open(db);
    expect(s.volume, 1.0);
    expect(s.librarySort, 'artist');
  });

  test('in-memory settings work without a database', () async {
    final s = SettingsService.inMemory();
    await s.setSearchHistory(['a']);
    expect(s.searchHistory, ['a']);
  });
}
