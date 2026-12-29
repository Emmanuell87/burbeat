// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/l10n/language.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/network/pc_finder.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/library/widgets/song_tile.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/sync/data/sync_store.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The PC's server as the app sees it: keeps each item's latest change
/// (as api/shared/library_store.py does) and counts changes.
class FakePc {
  int rev = 0;
  final tables = <String, Map<String, Map<String, dynamic>>>{
    'songs': {},
    'playlists': {},
    'entries': {},
  };
  Map<String, String> files = {};
  String? code;

  /// Off (out of reach): every call fails, as with Tailscale off.
  bool off = false;

  /// The only address it's at (null: any). At its old one there may be
  /// [another] PC with Burbeat.
  String? at;
  bool another = false;
  final keys = <String>{};

  /// What the user does while the next answer is on its way.
  Future<void> Function()? meanwhile;

  static String keyOf(String table, Map c) => switch (table) {
    'songs' => c['id'] as String,
    'playlists' => c['uid'] as String,
    _ => '${c['playlist']}|${c['song']}',
  };

  Map<String, dynamic> sync(Map<String, dynamic> body, {required bool local}) {
    int? next;
    for (final table in tables.keys) {
      for (final c in (body[table] as List).cast<Map<String, dynamic>>()) {
        final key = keyOf(table, c);
        final old = tables[table]![key];
        if (old == null ||
            (c['updated_at'] as int) > (old['updated_at'] as int)) {
          next ??= ++rev;
          tables[table]![key] = {
            ...c,
            'removed': c['removed'] == true,
            'rev': next,
          };
        }
      }
    }
    if (body['files'] != null) {
      expect(local, isTrue, reason: 'only the PC says where its files are');
      files = Map.of((body['files'] as Map).cast<String, String>());
    }
    final since = body['since'] as int;
    return {
      'rev': rev,
      for (final t in tables.keys)
        t: [
          for (final row in tables[t]!.values)
            if ((row['rev'] as int) > since) row,
        ],
      'on_pc': files.keys.toList(),
    };
  }

  /// [local]: the client is the PC itself.
  http.Client client({required bool local}) => MockClient((req) async {
    if (off) throw http.ClientException('unreachable');
    if (at != null && req.url.authority != at) {
      if (!another) throw http.ClientException('nobody there');
      return http.Response('{"detail": "not paired"}', 401);
    }
    final auth = req.headers['authorization'];
    final key = auth?.substring(7);
    final known = local || (key != null && keys.contains(key));
    Future<http.Response> json(Object body, [int status = 200]) async =>
        http.Response(jsonEncode(body), status);
    switch ((req.method, req.url.path)) {
      case ('GET', '/pair/check'):
        return known
            ? json({
                'device': local ? 'pc' : 'phone',
                'addresses': ['100.64.0.5:43827', '192.168.1.20:43827'],
              })
            : json({'detail': 'not paired'}, 401);
      case ('POST', '/pair/code'):
        return json({'code': code = '123456', 'seconds': 300});
      case ('POST', '/pair'):
        final body = jsonDecode(req.body) as Map;
        if (body['code'] != code) return json({'detail': 'Wrong code.'}, 400);
        code = null;
        keys.add('k${keys.length}');
        return json({'device': 'phone', 'key': keys.last});
      case ('POST', '/library/sync'):
        if (!known) return json({'detail': 'not paired'}, 401);
        final answer = sync(
          jsonDecode(req.body) as Map<String, dynamic>,
          local: local,
        );
        final act = meanwhile;
        meanwhile = null;
        await act?.call();
        return json(answer);
    }
    if (req.method == 'GET' && req.url.path.startsWith('/library/audio/')) {
      final id = req.url.pathSegments.last;
      final ok = local || keys.contains(req.url.queryParameters['key']);
      if (!ok) return json({'detail': 'not paired'}, 401);
      if (!files.containsKey(id)) return json({'detail': 'not here'}, 404);
      return http.Response.bytes(
        utf8.encode('audio of $id'),
        200,
        headers: {'content-type': 'audio/ogg'},
      );
    }
    return json({'detail': 'no'}, 404);
  });
}

/// Finds the PC at [found].
class FakeFinder extends PcFinder {
  String? found;
  final asked = <List<String>>[];

  @override
  Future<String?> find(String key, {List<String> known = const []}) async {
    asked.add(known);
    return found;
  }
}

/// One device: its own database, library, playlists and sync.
class Device {
  Device._(
    this.db,
    this.library,
    this.playlists,
    this.sync,
    this.store,
    this.path,
  );

  final String path;

  final DatabaseService db;
  final LibraryModel library;
  final PlaylistsModel playlists;
  final LibrarySync sync;
  final SyncStore store;

  static int _clock = 1000;

  static Future<Device> open(
    String path,
    http.Client client, {
    PcFinder? finder,
  }) async {
    final db = DatabaseService.at(path);
    final settings = await SettingsService.open(await db.database);
    final library = LibraryModel(settings, db: db);
    final playlists = PlaylistsModel(settings, db: db);
    await library.load();
    await playlists.load();
    final store = SyncStore(db);
    final recent = Directory(
      p.join(p.dirname(path), '${p.basenameWithoutExtension(path)}_recent'),
    )..createSync(recursive: true);
    final sync = LibrarySync(
      settings: settings,
      library: library,
      playlists: playlists,
      store: store,
      client: client,
      finder: finder,
      recentDir: () async => recent,
      clock: () => DateTime.fromMillisecondsSinceEpoch(_clock += 1000),
    );
    return Device._(db, library, playlists, sync, store, path);
  }

  Future<void> download(String id, String dir) async {
    final file = File(
      p.join(dir, '${p.basenameWithoutExtension(path)}-$id.opus'),
    )..writeAsStringSync('audio');
    if (library.has(id)) {
      // In the library from another device: now its file is here too.
      await library.replaceFile(id, file.path);
      return;
    }
    final song = Song(
      youtubeId: id,
      title: 'Song $id',
      author: 'Artist',
      filePath: file.path,
      duration: 200,
    );
    library.add(song.copyWith(id: await db.insertSong(song)));
  }

  Song song(String id) => library.songs.firstWhere((s) => s.youtubeId == id);

  Future<List<String>> playlist(String name) async {
    await playlists.load();
    final pl = playlists.playlists.firstWhere((p) => p.name == name);
    return [for (final s in await db.getPlaylistSongs(pl.id!)) s.youtubeId];
  }

  int playlistId(String name) =>
      playlists.playlists.firstWhere((p) => p.name == name).id!;
}

void main() {
  late Directory dir;
  late FakePc server;
  late Device pc;
  late Device phone;
  late FakeFinder finder;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burbeat_sync_');
    server = FakePc();
    pc = await Device.open(
      p.join(dir.path, 'pc.db'),
      server.client(local: true),
    );
    phone = await Device.open(
      p.join(dir.path, 'phone.db'),
      server.client(local: false),
      finder: finder = FakeFinder(),
    );
  });

  tearDown(() async {
    // One that started by itself (the PC is back) still writes.
    for (final one in [pc, phone]) {
      for (var i = 0; i < 100 && one.sync.isSyncing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    await (await pc.db.database).close();
    await (await phone.db.database).close();
    pc.sync.dispose();
    phone.sync.dispose();
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  test('the PC syncs itself; the phone pairs with the code', () async {
    await pc.sync.syncNow();
    expect(pc.sync.role, SyncRole.pc);
    await phone.sync.syncNow();
    expect(phone.sync.role, SyncRole.off);

    final code = await pc.sync.newCode();
    expect(await phone.sync.pair('000000', name: 'Phone'), tr.wrongCode);
    expect(await phone.sync.pair(code!.code, name: 'Phone'), isNull);
    expect(phone.sync.role, SyncRole.paired);
  });

  test('both libraries and playlists end up the same', () async {
    await pc.download('aaaaaaaaaaa', dir.path);
    await pc.download('bbbbbbbbbbb', dir.path);
    final gym = await pc.playlists.create('Gym');
    await pc.playlists.addSong(gym.id!, pc.song('aaaaaaaaaaa').id!);
    await phone.download('ccccccccccc', dir.path);

    await pc.sync.syncNow();
    final code = await pc.sync.newCode();
    await phone.sync.pair(code!.code, name: 'Phone');
    await pc.sync.syncNow();

    for (final d in [pc, phone]) {
      expect(d.library.songs.map((s) => s.youtubeId).toSet(), {
        'aaaaaaaaaaa',
        'bbbbbbbbbbb',
        'ccccccccccc',
      });
      expect(await d.playlist('Gym'), ['aaaaaaaaaaa']);
    }
    // Songs from the other device aren't downloaded here.
    expect(phone.song('aaaaaaaaaaa').isStream, isTrue);
    expect(phone.song('ccccccccccc').isStream, isFalse);
    expect(pc.song('ccccccccccc').isStream, isTrue);
    // The PC's own files are known; the phone plays them from there.
    expect(phone.sync.isOnPc('aaaaaaaaaaa'), isTrue);
    expect(phone.sync.isOnPc('ccccccccccc'), isFalse);
    expect(
      phone.sync.audioUrl('aaaaaaaaaaa'),
      contains('/library/audio/aaaaaaaaaaa?key='),
    );
    expect(pc.sync.audioUrl('aaaaaaaaaaa'), isNull);
  });

  group('changed here while the PC answers', () {
    setUp(() async {
      await pc.download('song_a', dir.path);
      await pc.download('song_b', dir.path);
      await pc.playlists.create('Mix');
      for (final id in ['song_a', 'song_b']) {
        await pc.playlists.addSong(pc.playlistId('Mix'), pc.song(id).id!);
      }
      await pc.sync.syncNow();
      final code = await pc.sync.newCode();
      expect(await phone.sync.pair(code!.code, name: 'Phone'), isNull);
      await phone.playlists.load();
    });

    Future<void> settle() async {
      await phone.sync.syncNow();
      await pc.sync.syncNow();
      await phone.sync.syncNow();
      await phone.library.load();
      await pc.library.load();
    }

    Set<String> songs(Device d) => {
      for (final s in d.library.songs) s.youtubeId,
    };

    test('a song added is sent', () async {
      server.meanwhile = () => phone.download('song_c', dir.path);
      await phone.sync.syncNow();
      await settle();
      expect(songs(phone), {'song_a', 'song_b', 'song_c'});
      expect(songs(pc), {'song_a', 'song_b', 'song_c'});
    });

    test('a song removed is sent', () async {
      server.meanwhile = () async =>
          phone.db.deleteSong(phone.song('song_a').id!);
      await phone.sync.syncNow();
      await settle();
      expect(songs(phone), {'song_b'});
      expect(songs(pc), {'song_b'});
    });

    test('a song just sent and removed doesn\'t come back', () async {
      await phone.download('song_c', dir.path);
      server.meanwhile = () async =>
          phone.db.deleteSong(phone.song('song_c').id!);
      await phone.sync.syncNow();
      await settle();
      expect(songs(phone), {'song_a', 'song_b'});
      expect(songs(pc), {'song_a', 'song_b'});
    });

    test('a playlist made, renamed and filled is sent', () async {
      await phone.playlists.create('New');
      server.meanwhile = () async {
        final id = phone.playlistId('New');
        await phone.playlists.editDetails(id, name: 'Newer', description: null);
        await phone.playlists.addSong(id, phone.song('song_b').id!);
        await phone.playlists.removeSong(
          phone.playlistId('Mix'),
          phone.song('song_a').id!,
        );
      };
      await phone.sync.syncNow();
      await settle();
      for (final d in [phone, pc]) {
        expect(await d.playlist('Newer'), ['song_b']);
        expect(await d.playlist('Mix'), ['song_b']);
        expect(d.playlists.playlists.length, 2);
      }
    });

    test('with something from the other device in the same answer', () async {
      await pc.download('song_d', dir.path);
      await pc.playlists.addSong(pc.playlistId('Mix'), pc.song('song_d').id!);
      await pc.sync.syncNow();
      server.meanwhile = () => phone.download('song_c', dir.path);
      await phone.sync.syncNow();
      expect(phone.library.has('song_d'), isTrue);
      await settle();
      const all = {'song_a', 'song_b', 'song_c', 'song_d'};
      expect(songs(phone), all);
      expect(songs(pc), all);
      expect(await phone.playlist('Mix'), ['song_a', 'song_b', 'song_d']);
    });

    test('nothing changed: nothing is sent again', () async {
      await settle();
      final rev = server.rev;
      await settle();
      expect(server.rev, rev);
    });
  });

  test('changes on both, offline, are joined; newest name wins', () async {
    await pc.download('aaaaaaaaaaa', dir.path);
    await pc.download('bbbbbbbbbbb', dir.path);
    await pc.download('ccccccccccc', dir.path);
    final gym = await pc.playlists.create('Gym');
    await pc.playlists.addSong(gym.id!, pc.song('aaaaaaaaaaa').id!);
    await pc.sync.syncNow();
    await phone.sync.pair((await pc.sync.newCode())!.code, name: 'Phone');

    // Offline: the PC adds b, the phone adds c and renames it.
    await pc.playlists.addSong(
      pc.playlistId('Gym'),
      pc.song('bbbbbbbbbbb').id!,
    );
    await phone.playlists.addSong(
      phone.playlistId('Gym'),
      phone.song('ccccccccccc').id!,
    );
    final pl = phone.playlists.byId(phone.playlistId('Gym'))!;
    await phone.playlists.editDetails(pl.id!, name: 'Gym 2', description: null);

    await pc.sync.syncNow();
    await phone.sync.syncNow();
    await pc.sync.syncNow();

    for (final d in [pc, phone]) {
      final songs = await d.playlist('Gym 2');
      expect(songs.toSet(), {'aaaaaaaaaaa', 'bbbbbbbbbbb', 'ccccccccccc'});
      expect(songs.first, 'aaaaaaaaaaa');
    }
    // Same order on both, and nothing left to send.
    expect(await pc.playlist('Gym 2'), await phone.playlist('Gym 2'));
    final rev = server.rev;
    await pc.sync.syncNow();
    await phone.sync.syncNow();
    expect(server.rev, rev);
  });

  test('the PC out of reach is known only once asked, and seen back at '
      'once', () async {
    await pc.download('aaaaaaaaaaa', dir.path);
    await pc.sync.syncNow();
    await phone.sync.pair((await pc.sync.newCode())!.code, name: 'Phone');
    expect(phone.sync.pcAway, isFalse);

    server.off = true;
    // A new launch: not known yet, so its songs aren't out of reach.
    final again = await Device.open(
      p.join(dir.path, 'phone.db'),
      server.client(local: false),
    );
    addTearDown(again.sync.dispose);
    expect(again.sync.pcAway, isFalse);
    await again.sync.syncNow();
    expect(again.sync.pcAway, isTrue);

    server.off = false;
    var told = 0;
    again.sync.addListener(() => told++);
    expect(await again.sync.checkPc(), isTrue);
    expect(again.sync.pcAway, isFalse);
    expect(told, greaterThan(0));
    // Back, it syncs: let it finish.
    for (var i = 0; i < 100 && again.sync.isSyncing; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });

  test('a phone with its own server: the PC away, its songs are streamed; '
      'only its own files wait for it', () async {
    phone.sync.settingsForTest
      ..ownServer = true
      ..setApiUrl('http://100.64.0.5:43817');
    await pc.sync.syncNow();
    final code = await pc.sync.newCode();
    expect(await phone.sync.pair(code!.code, name: 'Phone'), isNull);
    await pc.download('aaaaaaaaaaa', dir.path);
    await pc.sync.syncNow();
    await phone.sync.syncNow();
    final song = phone.song('aaaaaaaaaaa');
    final import = Song.stream(
      youtubeId: 'lclXXXXXXXX',
      title: 'Mine',
      author: 'Me',
    );
    expect(phone.sync.audioUrl(song.youtubeId), contains('100.64.0.5'));
    expect(phone.sync.outOfReach(song), isFalse);
    expect(SongPlace.of(song, phone.sync), SongPlace.pc);

    server.off = true;
    expect(await phone.sync.checkPc(), isFalse);
    expect(phone.sync.audioUrl(song.youtubeId), isNull);
    expect(phone.sync.outOfReach(song), isFalse);
    expect(SongPlace.of(song, phone.sync), SongPlace.stream);
    expect(phone.sync.outOfReach(import), isTrue);

    // Mobile data, and no streaming there: only what's here plays, whether
    // it would come from YouTube or from the PC.
    expect(phone.sync.outOfReach(song, canStream: false), isTrue);
    server.off = false;
    expect(await phone.sync.checkPc(), isTrue);
    expect(phone.sync.outOfReach(song), isFalse);
    expect(phone.sync.outOfReach(song, canStream: false), isTrue);
    await phone.download('aaaaaaaaaaa', dir.path);
    await phone.library.load();
    final here = phone.song('aaaaaaaaaaa');
    expect(phone.sync.outOfReach(here, canStream: false), isFalse);
    server.off = true;
    expect(await phone.sync.checkPc(), isFalse);

    // Without one, everything goes through the PC.
    phone.sync.settingsForTest.ownServer = false;
    expect(phone.sync.outOfReach(song), isTrue);
    expect(SongPlace.of(song, phone.sync), SongPlace.away);
  });

  group('the PC at another address', () {
    const old = '192.168.1.20:43827', now = '100.64.0.5:43827';
    late SettingsService settings;

    setUp(() async {
      settings = phone.sync.settingsForTest..ownServer = true;
      server.at = old;
      final code = await (pc.sync..settingsForTest.setApiUrl('http://$old'))
          .newCode();
      expect(
        await phone.sync.pair(
          code!.code,
          name: 'Phone',
          address: 'http://$old',
        ),
        isNull,
      );
      expect(phone.sync.role, SyncRole.paired);
      expect(settings.syncAddresses, [now, old]);
      expect(finder.asked, isEmpty); // where it was: nobody else is asked
      server.at = now;
      finder.found = 'http://$now';
    });

    test('is found, also where it said it could be', () async {
      await phone.sync.syncNow();
      expect(settings.pcUrl, 'http://$now');
      expect(phone.sync.pcReachable, isTrue);
      expect(finder.asked.single, [now, old]);
    });

    test('someone else has its old one: the pairing isn\'t lost', () async {
      server.another = true;
      await phone.sync.syncNow();
      expect(settings.pcUrl, 'http://$now');
      expect(settings.syncKey, isNotNull);
      expect(phone.sync.role, SyncRole.paired);
    });

    test('a song that doesn\'t come finds it too', () async {
      expect(await phone.sync.checkPc(), isFalse); // not made to wait
      for (var i = 0; i < 100 && !phone.sync.pcReachable; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(phone.sync.pcReachable, isTrue);
      expect(settings.pcUrl, 'http://$now');
    });

    test('not found: it stays paired, at the address it had', () async {
      finder.found = null;
      await phone.sync.syncNow();
      expect(settings.pcUrl, 'http://$old');
      expect(phone.sync.role, SyncRole.paired);
      expect(phone.sync.pcAway, isTrue);
    });

    test('unpaired on the PC: it\'s forgotten', () async {
      server
        ..at = null
        ..keys.clear();
      finder.found = null;
      await phone.sync.syncNow();
      expect(phone.sync.role, SyncRole.off);
      expect(settings.syncKey, isNull);
    });
  });

  test('plays from the PC, keeps a copy, and downloads from it', () async {
    await pc.download('aaaaaaaaaaa', dir.path);
    await pc.download('bbbbbbbbbbb', dir.path);
    await pc.sync.syncNow();
    await phone.sync.pair((await pc.sync.newCode())!.code, name: 'Phone');

    // Without copies in Settings: straight from the PC.
    await phone.sync.settingsForTest.setSyncKeepRecent(false);
    final straight = phone.sync.sourceFor('aaaaaaaaaaa')!;
    expect(straight, contains('/library/audio/aaaaaaaaaaa?key='));

    // Heard from the PC: a copy stays for when it's off, of what the
    // player reads (just asking where it is brings nothing).
    await phone.sync.settingsForTest.setSyncKeepRecent(true);
    final url = phone.sync.sourceFor('aaaaaaaaaaa')!;
    expect(url, startsWith('http://127.0.0.1:'));
    expect(url, isNot(contains('key=')));
    expect(phone.sync.isFromPc(Uri.parse(url)), isTrue);
    expect(phone.sync.sourceFor('aaaaaaaaaaa'), url);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(phone.sync.hasRecent('aaaaaaaaaaa'), isFalse);
    final heard = await http.get(Uri.parse(url));
    expect(heard.body, 'audio of aaaaaaaaaaa');
    // It's written in the background: wait for it (up to 5 s).
    for (var i = 0; i < 100 && !phone.sync.hasRecent('aaaaaaaaaaa'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(phone.sync.hasRecent('aaaaaaaaaaa'), isTrue);
    final kept = phone.sync.sourceFor('aaaaaaaaaaa')!;
    expect(File(kept).readAsStringSync(), 'audio of aaaaaaaaaaa');

    // Downloaded from the PC (no YouTube): its file is here now.
    final songsDir = Directory(p.join(dir.path, 'phone_songs'))..createSync();
    final b = phone.song('bbbbbbbbbbb');
    expect(await phone.sync.copyFromPc(b, dir: () async => songsDir), isTrue);
    expect(phone.library.fileOf('bbbbbbbbbbb'), endsWith('bbbbbbbbbbb.opus'));
    expect(phone.song('bbbbbbbbbbb').isStream, isFalse);
    expect(pc.sync.sourceFor('bbbbbbbbbbb'), isNull); // the PC has its file
  });

  test(
    'removing a download frees space; removing from the library removes it everywhere',
    () async {
      await pc.download('aaaaaaaaaaa', dir.path);
      await pc.download('bbbbbbbbbbb', dir.path);
      await pc.sync.syncNow();
      await phone.sync.pair((await pc.sync.newCode())!.code, name: 'Phone');

      // The phone downloads a (from the PC); later it removes the download.
      await phone.download('aaaaaaaaaaa', dir.path);
      await phone.library.load();
      expect(phone.song('aaaaaaaaaaa').isStream, isFalse);
      await phone.store.forgetFile('aaaaaaaaaaa');
      await phone.library.load();
      await phone.sync.syncNow();
      await pc.sync.syncNow();
      expect(pc.song('aaaaaaaaaaa').isStream, isFalse); // still on the PC
      expect(phone.song('aaaaaaaaaaa').isStream, isTrue);

      // The PC removes b from the library: gone on the phone too.
      final b = pc.song('bbbbbbbbbbb');
      await pc.library.deleteFromDisk(b);
      pc.library.remove(b);
      expect(File(b.filePath).existsSync(), isFalse);
      await pc.sync.syncNow();
      await phone.sync.syncNow();
      expect(phone.library.has('bbbbbbbbbbb'), isFalse);
      expect(phone.library.has('aaaaaaaaaaa'), isTrue);
    },
  );
}
