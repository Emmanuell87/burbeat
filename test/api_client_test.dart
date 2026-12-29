// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/config/app_config.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/network/api_client.dart';
import 'package:burbeat/core/platform/local_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A phone's own server, with a key everyone can read.
class _OwnServer extends LocalServer {
  _OwnServer() : super(phone: true);

  @override
  String? keyFor(String api) => LocalServer.isHere(api) ? 'own' : null;
}

void main() {
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_api_client_');
    final db = DatabaseService.at(p.join(dir.path, 'a.db'));
    settings = await SettingsService.open(await db.database);
    await settings.setApiUrl('http://100.64.0.5:8000');
  });

  test('the key goes to the server, and only to it', () async {
    final sent = <String, String?>{};
    final client = ApiClient(
      settings,
      MockClient((req) async {
        sent[req.url.toString()] = req.headers['authorization'];
        return http.Response('', 200);
      }),
    );
    await settings.setSyncKey(null);
    await client.get(Uri.parse('http://100.64.0.5:8000/search?q=a'));
    expect(sent.values.single, isNull); // not paired (or the PC itself)

    sent.clear();
    await settings.setSyncKey('secret');
    await client.get(Uri.parse('http://100.64.0.5:8000/search?q=a'));
    await client.get(Uri.parse('https://lrclib.net/api/get?x=1'));
    await client.get(Uri.parse('https://i.ytimg.com/vi/x/hq.jpg'));
    await client.get(Uri.parse('http://100.64.0.5:9000/other'));
    expect(sent, {
      'http://100.64.0.5:8000/search?q=a': 'Bearer secret',
      'https://lrclib.net/api/get?x=1': null,
      'https://i.ytimg.com/vi/x/hq.jpg': null,
      'http://100.64.0.5:9000/other': null,
    });
  });

  test('a phone with its own server: each one gets its own key', () async {
    final was = LocalServer.instance;
    addTearDown(() {
      LocalServer.instance = was;
      settings.ownServer = false;
    });
    LocalServer.instance = _OwnServer();
    settings.ownServer = true;
    await settings.setSyncKey('secret');
    final sent = <String, String?>{};
    final client = ApiClient(
      settings,
      MockClient((req) async {
        sent[req.url.host] = req.headers['authorization'];
        return http.Response('', 200);
      }),
    );
    await client.get(Uri.parse('${settings.apiUrl}/search?q=a'));
    await client.get(Uri.parse('${settings.pcUrl}/library/sync'));
    await client.get(Uri.parse('https://lrclib.net/api/get?x=1'));
    expect(sent, {
      '127.0.0.1': 'Bearer own',
      '100.64.0.5': 'Bearer secret',
      'lrclib.net': null,
    });
  });

  test('a typed address gets what it lacks', () {
    expect(AppConfig.serverUrl(' 100.64.0.5 '), 'http://100.64.0.5:43817');
    expect(AppConfig.serverUrl('100.64.0.5:9000'), 'http://100.64.0.5:9000');
    expect(AppConfig.serverUrl('http://my-pc/'), 'http://my-pc:43817');
    expect(AppConfig.serverUrl('https://pc.x.ts.net'), 'https://pc.x.ts.net');
    for (final wrong in ['', 'my pc', 'ftp://x', 'http://']) {
      expect(AppConfig.serverUrl(wrong), isNull, reason: wrong);
    }
  });

  test("the player's address carries the key", () {
    expect(
      ApiClient.withKey('http://100.64.0.5:8000/play/x?quality=high', 'k'),
      'http://100.64.0.5:8000/play/x?quality=high&key=k',
    );
    expect(ApiClient.withKey('http://h/play/x', null), 'http://h/play/x');
  });
}
