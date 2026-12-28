import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/logging.dart';

/// Where the server that comes with the app is.
enum LocalServerState {
  /// This build has none (development), or another one is used.
  none,
  starting,
  running,

  /// It doesn't start, or keeps closing.
  failed,
}

/// The server's folder (`python`, `packages`, `app`, `tools`) and what it's
/// started with.
class ServerFiles {
  const ServerFiles({
    required this.folder,
    required this.python,
    this.environment = const {},
  });

  final Directory folder;
  final String python;
  final Map<String, String> environment;
}

/// The server inside the app: on Windows, the `server` folder next to the
/// executable (made by the server's `packaging/build_server.py`); on
/// Android, inside the installed app (`packaging/build_phone.py`), unpacked
/// the first time.
///
/// It starts with the app and closes with it, however the app ends: it
/// leaves when the standard input the app holds open does. If it closes
/// alone it's started again. On a PC, one already answering at the address
/// (left on by the user, or by another window of the app) is used while it
/// lasts. With anything else at its port, it goes to another ([reached]).
class LocalServer {
  LocalServer({
    Directory? folder,
    this.data,
    http.Client? client,
    Future<Process> Function(
      String program,
      List<String> arguments,
      Map<String, String> environment,
    )?
    run,
    Future<bool> Function(int port)? isFree,
    bool? phone,
    this.retryAfter = const Duration(seconds: 1),
    this.giveUpAfter = const Duration(seconds: 40),
    this.watchEvery = const Duration(seconds: 3),
  }) : _folder = folder,
       _client = client ?? http.Client(),
       _run = run ?? _start,
       _isFree = isFree ?? _nobodyAt,
       _phone = phone ?? Platform.isAndroid;

  /// The app's.
  static LocalServer instance = LocalServer();

  static const _channel = MethodChannel('burbeat/server');

  final Directory? _folder;

  /// Where the server keeps its things (by default, with the app's).
  final Directory? data;
  final http.Client _client;
  final Future<Process> Function(String, List<String>, Map<String, String>)
  _run;
  final Future<bool> Function(int) _isFree;
  final bool _phone;

  /// Before starting it again when it closes; longer each time.
  final Duration retryAfter;

  /// How long it can take to answer.
  final Duration giveUpAfter;

  /// How often one that isn't the app's is checked to be still there.
  final Duration watchEvery;

  /// Closing this many times in a row, it's left.
  static const int _tries = 3;

  final ValueNotifier<LocalServerState> state = ValueNotifier(
    LocalServerState.none,
  );
  Completer<void>? _starting;
  Completer<void>? _placing;
  Process? _process;

  /// The port it was asked for and the one it's at, when that one was taken.
  ({int asked, int at})? _moved;
  bool _hasOnPhone = false;
  Directory? _unpacked;

  /// Each start or stop is a turn: what was left waiting from one before
  /// does nothing.
  int _turn = 0;

  /// On a phone every app reaches this address, so the server only answers
  /// who brings this, made for each launch.
  late final String _ownKey = [
    for (var i = 0; i < 32; i++) Random.secure().nextInt(16).toRadixString(16),
  ].join();

  static Future<Process> _start(
    String program,
    List<String> arguments,
    Map<String, String> environment,
  ) => Process.start(program, arguments, environment: environment);

  /// Done once requests can be sent: at once, but while it starts.
  Future<void>? get starting => _starting?.future;

  /// Done once [reached] is right: almost at once.
  Future<void>? get placing => _placing?.future;

  /// Where the server asked for at [api] really is: another port, if the
  /// app's own found that one taken.
  String reached(String api) {
    final moved = _moved;
    if (moved == null || !isUsed(api)) return api;
    final uri = Uri.parse(api);
    return uri.port == moved.asked ? '${uri.replace(port: moved.at)}' : api;
  }

  /// Where it is (it may not be there).
  Directory get folder =>
      _folder ??
      _unpacked ??
      Directory(p.join(p.dirname(Platform.resolvedExecutable), 'server'));

  File get _python => File(p.join(folder.path, 'python', 'python.exe'));

  /// Whether the app comes with it. On a phone, once [look]ed for.
  bool get comesWithApp => _phone ? _hasOnPhone : _python.existsSync();

  /// Whether [api] is this device.
  static bool isHere(String api) =>
      const {'localhost', '127.0.0.1'}.contains(Uri.tryParse(api)?.host);

  /// Whether it's the server at [api].
  bool isUsed(String api) => isHere(api) && comesWithApp;

  /// What requests to [api] have to bring, if it's this one and asks.
  String? keyFor(String api) => _phone && isUsed(api) ? _ownKey : null;

  /// A phone: finds out whether this build has it.
  Future<void> look() async {
    if (!_phone) return;
    try {
      _hasOnPhone = await _channel.invokeMethod<bool>('has') ?? false;
    } catch (e) {
      logW('[Server] $e');
    }
  }

  /// A phone: unpacks it, unless it was already; where its programs are.
  Future<String> _unpack() async {
    final at = (await _channel.invokeMapMethod<String, String>('unpack'))!;
    _unpacked = Directory(at['folder']!);
    return at['programs']!;
  }

  /// [folder], with its files there (a phone that uses a PC's server may
  /// not have unpacked them yet).
  Future<Directory> filledFolder() async {
    if (_phone && _hasOnPhone && _unpacked == null) await _unpack();
    return folder;
  }

  Future<ServerFiles> _files(Directory kept) async {
    if (!_phone) return ServerFiles(folder: folder, python: _python.path);
    final programs = await _unpack();
    final unpacked = folder, root = unpacked.path;
    // What a server that was cut short left behind.
    final temporary = Directory('${kept.path}/tmp');
    if (await temporary.exists()) await temporary.delete(recursive: true);
    await temporary.create(recursive: true);
    return ServerFiles(
      folder: unpacked,
      python: '$programs/libpy.so',
      environment: {
        'PYTHONHOME': root,
        'PYTHONPATH': '$root/app/phone/lite:$root/packages:$root/app',
        'LD_LIBRARY_PATH': programs,
        'BURBEAT_ANDROID_LIBS': programs,
        'BURBEAT_OWN_KEY': _ownKey,
        'TMPDIR': temporary.path,
        'HOME': kept.path,
      },
    );
  }

  /// Starts it, if this build has it and [api] is this device.
  Future<void> start(String api) async {
    if (!isUsed(api)) return;
    var address = Uri.parse(api);
    if (_moved case final moved? when moved.at == address.port) {
      address = address.replace(port: moved.asked);
    }
    final turn = ++_turn;
    final starting = _starting = Completer<void>();
    final placing = _placing = Completer<void>();
    state.value = LocalServerState.starting;
    try {
      // On a phone another's doesn't answer this app, and mustn't be told
      // its key. Asking a port nobody has takes Windows two seconds to refuse.
      final there =
          !_phone &&
          !await _isFree(address.port) &&
          await _answers(address, const Duration(seconds: 1));
      if (turn != _turn) return;
      if (there) {
        _moved = null;
      } else {
        await _place(address);
      }
      placing.complete();
      final kept =
          data ??
          Directory(
            p.join((await getApplicationSupportDirectory()).path, 'server'),
          );
      if (turn != _turn) return;
      if (there) {
        logI('[Server] one is already on at $address');
        state.value = LocalServerState.running;
        _watch(turn, address, kept);
        return;
      }
      await _launch(turn, address, kept, 1);
    } catch (e) {
      logE('[Server] $e');
      if (turn == _turn) state.value = LocalServerState.failed;
    } finally {
      if (!placing.isCompleted) placing.complete();
      if (_placing == placing) _placing = null;
      starting.complete();
      if (_starting == starting) _starting = null;
    }
  }

  /// Where it goes: the port of [address], or if something else has it, one
  /// of the next (the same ones every time), or any.
  Future<Uri> _place(Uri address) async {
    final asked = address.port;
    for (final port in {
      ?_moved?.at, // where it was: what was asked of it is still right
      for (var i = 0; i < 10; i++) asked + i,
    }) {
      if (port <= 65535 && await _isFree(port)) return _placeAt(address, port);
    }
    final any = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = any.port;
    await any.close();
    return _placeAt(address, port);
  }

  Uri _placeAt(Uri address, int port) {
    if (port == address.port) {
      _moved = null;
      return address;
    }
    if (_moved?.at != port) {
      logI('[Server] port ${address.port} is taken: it goes to $port');
    }
    _moved = (asked: address.port, at: port);
    return address.replace(port: port);
  }

  /// [api] is the server in use from now on: starts this one if it's this
  /// one, closes it if it isn't.
  Future<void> use(String api) async {
    if (!isUsed(api)) return stop();
    if (state.value
        case LocalServerState.starting || LocalServerState.running) {
      return;
    }
    await start(api);
  }

  /// The one in use isn't the app's: when it goes, the app starts its own.
  void _watch(int turn, Uri address, Directory kept) {
    Timer.periodic(watchEvery, (timer) async {
      if (turn != _turn) return timer.cancel();
      if (!timer.isActive || !await _isFree(address.port)) return;
      if (!timer.isActive) return;
      timer.cancel();
      logI('[Server] the one in use is gone');
      _launchLater(turn, address, kept, 1, Duration.zero);
    });
  }

  static Future<bool> _nobodyAt(int port) async {
    try {
      final socket = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      );
      await socket.close();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// [asked]: the address it's for, not where it ends up.
  Future<void> _launch(int turn, Uri asked, Directory kept, int attempt) async {
    final files = await _files(kept);
    if (turn != _turn) return;
    final address = await _place(asked);
    if (turn != _turn) return;
    final since = Stopwatch()..start();
    final process = await _run(files.python, [
      p.join(files.folder.path, 'app', 'serve.py'),
      '--data',
      kept.path,
      '--port',
      '${address.port}',
      '--with-parent',
    ], files.environment);
    // Unread, they'd fill up and stop it. What matters is in its own log.
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    if (turn != _turn) return unawaited(process.stdin.close());
    _process = process;
    var closed = false;
    unawaited(
      process.exitCode.then((code) {
        closed = true;
        if (turn != _turn) return;
        _onClosed(turn, asked, kept, attempt, code, since.elapsed);
      }),
    );
    while (!closed && turn == _turn && since.elapsed < giveUpAfter) {
      if (await _answers(address, const Duration(milliseconds: 500))) {
        if (turn != _turn) return;
        logI('[Server] on in ${since.elapsedMilliseconds} ms');
        state.value = LocalServerState.running;
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (closed || turn != _turn) return; // [_onClosed] goes on from here
    logW('[Server] no answer in ${giveUpAfter.inSeconds} s');
    state.value = LocalServerState.failed;
  }

  void _onClosed(
    int turn,
    Uri address,
    Directory kept,
    int attempt,
    int code,
    Duration lasted,
  ) {
    _process = null;
    // On for a while, it isn't that it can't start: it counts from zero.
    final next = lasted > const Duration(minutes: 5) ? 1 : attempt + 1;
    logW('[Server] closed by itself ($code) after ${lasted.inSeconds} s');
    if (next > _tries) {
      state.value = LocalServerState.failed;
      return;
    }
    _launchLater(turn, address, kept, next, retryAfter * attempt);
  }

  void _launchLater(
    int turn,
    Uri address,
    Directory kept,
    int attempt,
    Duration wait,
  ) {
    state.value = LocalServerState.starting;
    Timer(wait, () async {
      if (turn != _turn) return;
      try {
        await _launch(turn, address, kept, attempt);
      } catch (e) {
        logE('[Server] $e');
        if (turn == _turn) state.value = LocalServerState.failed;
      }
    });
  }

  Future<bool> _answers(Uri address, Duration wait) async {
    try {
      final key = keyFor('$address');
      final answer = await _client
          .get(
            address.replace(path: '/health'),
            headers: {if (key != null) 'authorization': 'Bearer $key'},
          )
          .timeout(wait);
      // Not any program that answers there.
      return answer.statusCode == 200 && answer.body.contains('yt_dlp_version');
    } catch (_) {
      return false;
    }
  }

  /// Closes it. The app doesn't need to when it ends: it goes away with it.
  Future<void> stop() async {
    _turn++;
    final process = _process;
    _process = null;
    state.value = LocalServerState.none;
    await process?.stdin.close();
  }
}
