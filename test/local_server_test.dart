// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The server that comes with the app: started when there's one and none is
// on, waited for, and started again if it closes.

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/network/api_client.dart';
import 'package:burbeat/core/platform/listening_ports.dart';
import 'package:burbeat/core/platform/local_server.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

const _api = 'http://localhost:43817';
const _health = '{"status":"ok","yt_dlp_version":"2026.12.12"}';

/// The app's end of it: closing it closes the server.
class _Stdin implements IOSink {
  bool closed = false;
  @override
  Future<void> close() async => closed = true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Process implements Process {
  final _exit = Completer<int>();
  void close(int code) => _exit.complete(code);
  @override
  Future<int> get exitCode => _exit.future;
  @override
  final IOSink stdin = _Stdin();
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory folder;
  late List<List<String>> runs;
  late List<_Process> processes;
  late bool on;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('burbeat_server_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    File(
      p.join(folder.path, 'python', 'python.exe'),
    ).createSync(recursive: true);
    runs = [];
    processes = [];
    on = false;
  });

  LocalServer server({Directory? at, bool answers = true}) => LocalServer(
    folder: at ?? folder,
    data: Directory(p.join(folder.path, 'data')),
    retryAfter: const Duration(milliseconds: 10),
    giveUpAfter: const Duration(milliseconds: 500),
    isFree: (port) async => !on,
    client: MockClient((r) async {
      if (!on) throw const SocketException('off');
      return http.Response(_health, 200);
    }),
    phone: false,
    run: (program, arguments, environment) async {
      runs.add([program, ...arguments]);
      if (answers) Timer(const Duration(milliseconds: 50), () => on = true);
      final one = _Process();
      processes.add(one);
      return one;
    },
  );

  test('a build without it, or an address elsewhere: nothing', () async {
    final none = server(at: Directory(p.join(folder.path, 'none')));
    await none.start(_api);
    expect((none.state.value, none.starting), (LocalServerState.none, null));
    final other = server();
    await other.start('http://192.168.1.20:43817');
    expect(other.state.value, LocalServerState.none);
    expect(runs, isEmpty);
  });

  test('it starts, at the address\'s port, and is waited for', () async {
    final s = server();
    final started = s.start(_api);
    expect(s.state.value, LocalServerState.starting);
    expect(s.starting, isNotNull);
    await started;
    expect(s.state.value, LocalServerState.running);
    expect(s.starting, isNull);
    expect(runs.single.first, endsWith('python.exe'));
    expect(runs.single.join(' '), contains('--port 43817 --with-parent'));
  });

  test(
    'closing by itself, it starts again; always closing, it\'s left',
    () async {
      final s = server();
      await s.start(_api);
      for (final left in [2, 3]) {
        on = false;
        processes.last.close(1);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(s.state.value, LocalServerState.starting);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect((runs.length, s.state.value), (left, LocalServerState.running));
      }
      on = false;
      processes.last.close(1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect((runs.length, s.state.value), (3, LocalServerState.failed));
    },
  );

  test('one that never answers doesn\'t keep the app waiting', () async {
    final s = server(answers: false);
    await s.start(_api);
    expect((s.state.value, s.starting), (LocalServerState.failed, null));
  });

  test(
    'another address chosen, it closes; this one again, it starts',
    () async {
      final s = server();
      await s.start(_api);
      await s.use(_api); // already on
      expect(runs, hasLength(1));
      await s.use('http://192.168.1.20:43817');
      expect(s.state.value, LocalServerState.none);
      expect((processes.single.stdin as _Stdin).closed, isTrue);
      on = false;
      processes.single.close(0); // closed on purpose: not started again
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect((runs.length, s.state.value), (1, LocalServerState.none));
      await s.use(_api);
      expect((runs.length, s.state.value), (2, LocalServerState.running));
    },
  );

  group('on a phone', () {
    const channel = MethodChannel('burbeat/server');
    late bool has;
    late List<Map<String, String>> environments;
    late Set<String?> keys;

    setUp(() {
      has = true;
      environments = [];
      keys = {};
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => switch (call.method) {
              'has' => has,
              _ => {'folder': '${folder.path}/files', 'programs': '/libs'},
            },
          );
    });

    LocalServer phone() => LocalServer(
      phone: true,
      data: Directory(p.join(folder.path, 'data')),
      isFree: (port) async => !on,
      client: MockClient((r) async {
        if (!on) throw const SocketException('off');
        keys.add(r.headers['authorization']);
        return http.Response(_health, 200);
      }),
      run: (program, arguments, environment) async {
        runs.add([program, ...arguments]);
        environments.add(environment);
        on = true;
        return _Process();
      },
    );

    test('a build without it uses none', () async {
      has = false;
      final s = phone();
      await s.look();
      await s.start(_api);
      expect((s.comesWithApp, s.state.value), (false, LocalServerState.none));
      expect(s.keyFor(_api), isNull);
      expect(runs, isEmpty);
    });

    test('it runs what Android installed, and only answers the app', () async {
      final s = phone();
      await s.look();
      await s.start(_api);
      expect(s.state.value, LocalServerState.running);
      expect(runs.single.first, '/libs/libpy.so');
      final key = s.keyFor(_api)!;
      expect(key, hasLength(32));
      expect(environments.single['BURBEAT_OWN_KEY'], key);
      expect(environments.single['PYTHONHOME'], '${folder.path}/files');
      expect(keys, {'Bearer $key'});
      // Never told to another server, and another one each launch.
      expect(s.keyFor('http://192.168.1.20:43817'), isNull);
      final next = phone();
      await next.look();
      expect(next.keyFor(_api), isNot(key));

      final was = LocalServer.instance;
      addTearDown(() => LocalServer.instance = was);
      LocalServer.instance = s;
      final sent = <String?>[];
      final api = ApiClient(
        null,
        MockClient((r) async {
          sent.add(r.headers['authorization']);
          return http.Response('', 200);
        }),
      );
      await api.get(Uri.parse('$_api/search'));
      await api.get(Uri.parse('https://lrclib.net/api/get'));
      expect(sent, ['Bearer $key', null]);
    });
  });

  test('Windows says which ports are in use', () async {
    for (final address in [
      InternetAddress.loopbackIPv4,
      InternetAddress.loopbackIPv6,
    ]) {
      final one = await ServerSocket.bind(address, 0);
      expect(windowsListensAt(one.port), isTrue, reason: '$address');
      await one.close();
      expect(windowsListensAt(one.port), isFalse, reason: '$address');
    }
  }, skip: !Platform.isWindows);

  group('its port taken by something else', () {
    late Set<int> taken;
    late List<Uri> asked;
    late Set<String?> keys;

    /// [theirs]: what answers at the port taken (null: nothing does).
    LocalServer among({String? theirs, bool phone = false}) {
      late LocalServer s;
      return s = LocalServer(
        folder: folder,
        data: Directory(p.join(folder.path, 'data')),
        retryAfter: const Duration(milliseconds: 10),
        phone: phone,
        isFree: (port) async => !taken.contains(port),
        client: MockClient((r) async {
          asked.add(r.url);
          final own = runs.isNotEmpty && runs.last.contains('${r.url.port}');
          if (own) return http.Response(_health, 200);
          keys.add(r.headers['authorization']);
          if (theirs == null) throw const SocketException('silent');
          return http.Response(theirs, 200);
        }),
        run: (program, arguments, environment) async {
          // What's asked of it from here on goes to the right one.
          expect(s.reached(_api), endsWith(':${arguments[4]}'));
          runs.add([program, ...arguments]);
          final one = _Process();
          processes.add(one);
          return one;
        },
      );
    }

    setUp(() {
      taken = {43817, 43818};
      asked = [];
      keys = {};
    });

    for (final (what, theirs) in [
      ('silent', null),
      ('that answers', '<html>ok</html>'),
      // It'd have someone else's library.
      ('that is another server like it', _health),
    ]) {
      test('a program $what: it goes to the next free one', () async {
        final s = among(theirs: theirs);
        expect(s.reached(_api), _api);
        await s.start(_api);
        expect(s.state.value, LocalServerState.running);
        expect(runs.single, contains('43819'));
        expect(s.reached(_api), 'http://localhost:43819');
        expect(asked.map((u) => u.port).toSet(), {43819}); // only its own
        // Another server's address is left as it is.
        const pc = 'http://192.168.1.20:43817';
        expect(s.reached(pc), pc);
        // Tried again from Settings, with the address it's at now.
        await s.use(s.reached(_api));
        expect(runs, hasLength(1));
      });
    }

    test(
      'known before it has started: addresses made then are right',
      () async {
        final s = among();
        final started = s.start(_api);
        await s.placing;
        expect(runs, isEmpty);
        expect(s.reached(_api), 'http://localhost:43819');
        await started;
        expect((s.placing, s.starting), (null, null));
      },
    );

    test('nothing of the app goes to the one that has its port', () async {
      final was = LocalServer.instance;
      addTearDown(() => LocalServer.instance = was);
      final s = LocalServer.instance = among(theirs: _health);
      final settings = SettingsService.inMemory();
      await s.start(settings.apiUrl);
      // The music, and the library shared (another's would be copied here).
      expect(settings.apiUrl, 'http://localhost:43819');
      expect(settings.pcUrl, 'http://localhost:43819');
      expect(settings.serverAddress, _api); // as it's shown to be edited
      // A PC typed in Settings stays the one typed.
      await settings.setApiUrl('http://192.168.1.20:43817');
      expect(settings.pcUrl, 'http://192.168.1.20:43817');
    });

    test('starting again, it stays where it was', () async {
      final s = among();
      await s.start(_api);
      taken.remove(43817); // the other program closed
      processes.last.close(1);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((runs.length, runs.last.contains('43819')), (2, true));
      expect(s.state.value, LocalServerState.running);
      // Stopped, and started some other day: its own.
      await s.stop();
      taken.add(43819);
      await s.start(s.reached(_api));
      expect(runs.last, contains('43817'));
      expect(s.reached(_api), _api);
    });

    test('all the next ones taken: any', () async {
      taken = {for (var i = 0; i < 10; i++) 43817 + i};
      final s = among();
      await s.start(_api);
      expect(s.state.value, LocalServerState.running);
      expect(taken, isNot(contains(Uri.parse(s.reached(_api)).port)));
    });

    test('a phone tells its key to nobody else', () async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('burbeat/server'),
            (call) async => call.method == 'has'
                ? true
                : {'folder': '${folder.path}/files', 'programs': '/libs'},
          );
      final s = among(theirs: _health, phone: true);
      await s.look();
      await s.start(_api);
      expect(s.state.value, LocalServerState.running);
      expect(asked.map((u) => u.port).toSet(), {43819});
      expect(keys, isEmpty);
      expect(s.keyFor(s.reached(_api)), isNotNull);
    });
  });

  test('requests to it wait while it starts', () async {
    final was = LocalServer.instance;
    addTearDown(() => LocalServer.instance = was);
    final s = LocalServer.instance = server();
    final asked = <bool>[];
    final api = ApiClient(
      null,
      MockClient((r) async {
        asked.add(on);
        return http.Response('', 200);
      }),
    );
    unawaited(s.start(_api));
    await api.get(Uri.parse('$_api/search'));
    expect(asked, [true]);
  });
}
