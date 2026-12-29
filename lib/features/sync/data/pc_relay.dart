// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/utils/logging.dart';
import '../../downloads/data/storage_paths.dart';

/// The PC's songs on their way to the player, kept as they pass: the player
/// reads them from an address in this device, and what comes from the PC
/// for it is the copy that stays. One download for both.
///
/// A copy lives as long as the player wants the song: once it lets go of it
/// (skipped) before it's all here, the rest isn't fetched and nothing stays.
class PcRelay {
  PcRelay({
    required http.Client client,
    required Future<Directory> Function() dir,
    required File? Function(String id) kept,
    required bool Function() mayKeep,
    required Future<void> Function(String id, File file) onKept,
    this.grace = const Duration(seconds: 1),
    this.maxBytes = 100 << 20,
  }) : _client = client,
       _dir = dir,
       _kept = kept,
       _mayKeep = mayKeep,
       _onKept = onKept;

  final http.Client _client;
  final Future<Directory> Function() _dir;
  final File? Function(String id) _kept;
  final bool Function() _mayKeep;
  final Future<void> Function(String id, File file) _onKept;

  /// How long a song nobody reads is still fetched: the player closes and
  /// opens again to jump inside it. Short: skipped, it's mobile data wasted.
  final Duration grace;

  /// Longer ones only pass through (they're held in memory as they come).
  final int maxBytes;

  /// Asked for further than this ahead of what's here (a jump, or the end
  /// of the file for its length): from the PC, without waiting.
  static const _ahead = 256 << 10;
  static const _piece = 64 << 10;

  HttpServer? _server;
  Future<void>? _starting;

  /// In every address: another app of this device can't guess it.
  final String _token = [
    for (var i = 0, r = Random.secure(); i < 16; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  final _sources = <String, Uri>{};
  final _arriving = <String, _Arrival>{};

  Future<void> start() => _starting ??= () async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      server.listen(
        (r) => unawaited(_answer(r)),
        onError: (Object e) => logW('[Relay] $e'),
      );
    } catch (e) {
      _starting = null; // songs come straight from the PC, without a copy
      logW('[Relay] not started: $e');
    }
  }();

  Future<void> close() async {
    for (final a in _arriving.values.toList()) {
      a.stop();
    }
    _arriving.clear();
    await _server?.close(force: true);
    _server = null;
  }

  /// Where the player reads [id], which the PC has at [source]; the same
  /// every time. Null if this isn't running.
  String? urlFor(String id, String source) {
    final server = _server;
    if (server == null) return null;
    _sources[id] = Uri.parse(source);
    return 'http://127.0.0.1:${server.port}/$_token/${Uri.encodeComponent(id)}';
  }

  bool isMine(Uri url) =>
      _server != null &&
      url.host == '127.0.0.1' &&
      url.port == _server!.port &&
      url.pathSegments.firstOrNull == _token;

  Future<void> _answer(HttpRequest request) async {
    final path = request.uri.pathSegments;
    final id = path.length == 2 && path.first == _token ? path.last : null;
    final source = _sources[id];
    if (id == null || source == null || request.method != 'GET') {
      return _refuse(request, HttpStatus.notFound);
    }
    try {
      final file = _kept(id);
      if (file != null && file.existsSync()) {
        return await _fromFile(request, file);
      }
      if (_mayKeep()) {
        final arrival = _arriving[id] ??= _arrive(id, source);
        if (await _fromArrival(request, id, arrival)) return;
      }
      await _through(request, source);
    } catch (e) {
      logW('[Relay] $id: $e');
      await _refuse(request, HttpStatus.badGateway);
    }
  }

  Future<void> _refuse(HttpRequest request, int status) async {
    try {
      request.response.statusCode = status;
      await request.response.close();
    } catch (_) {} // already answering, or gone
  }

  _Arrival _arrive(String id, Uri source) {
    final arrival = _Arrival(_client, source, maxBytes);
    unawaited(
      arrival.finished.then((bytes) async {
        if (bytes != null) await _keep(id, bytes);
        // From now on it's the file's, or the next try's.
        if (identical(_arriving[id], arrival)) _arriving.remove(id);
      }),
    );
    return arrival;
  }

  Future<void> _keep(String id, Uint8List bytes) async {
    try {
      final dir = await _dir();
      final part = File(StoragePaths.join(partsOf(dir).path, id));
      await part.parent.create(recursive: true);
      await part.writeAsBytes(bytes, flush: true);
      await _onKept(id, await part.rename(StoragePaths.join(dir.path, id)));
    } catch (e) {
      logW('[Relay] $id not kept: $e');
    }
  }

  /// Copies being written, apart from the whole ones.
  static Directory partsOf(Directory dir) =>
      Directory(StoragePaths.join(dir.path, 'arriving'));

  /// The song as it comes. False: it can't be kept, nothing answered yet.
  Future<bool> _fromArrival(
    HttpRequest request,
    String id,
    _Arrival arrival,
  ) async {
    arrival.enter();
    try {
      if (!await arrival.ready) {
        if (arrival.error case final e?) throw e;
        return false;
      }
      final range = _rangeOf(request, arrival.size);
      if (range == null) {
        await _refuse(request, HttpStatus.requestedRangeNotSatisfiable);
        return true;
      }
      if (range.start > arrival.have + _ahead) return false;
      await _send(request, range, arrival.size, arrival.type, (from) async {
        while (arrival.have <= from) {
          if (arrival.stopped) throw arrival.error ?? 'stopped';
          await arrival.more;
        }
        final to = min(min(arrival.have, range.end), from + _piece);
        return Uint8List.sublistView(arrival.bytes, from, to);
      });
      return true;
    } finally {
      arrival.leave(grace);
    }
  }

  Future<void> _fromFile(HttpRequest request, File file) async {
    final size = await file.length();
    final range = _rangeOf(request, size);
    if (range == null) {
      return _refuse(request, HttpStatus.requestedRangeNotSatisfiable);
    }
    final open = await file.open();
    try {
      await _send(request, range, size, null, (from) async {
        await open.setPosition(from);
        return open.read(min(_piece, range.end - from));
      });
    } finally {
      await open.close();
    }
  }

  /// Straight from the PC, nothing kept.
  Future<void> _through(HttpRequest request, Uri source) async {
    final ask = http.Request('GET', source);
    if (request.headers.value('range') case final r?) ask.headers['range'] = r;
    final answer = await _client.send(ask).timeout(_Arrival.patience);
    final response = request.response..statusCode = answer.statusCode;
    for (final name in const ['content-type', 'content-range']) {
      if (answer.headers[name] case final v?) response.headers.set(name, v);
    }
    response.headers.set('accept-ranges', 'bytes');
    response.headers.chunkedTransferEncoding = false;
    response.contentLength = answer.contentLength ?? -1;
    response.persistentConnection = false;
    final reader = await _Reader.of(response);
    try {
      await for (final chunk in answer.stream) {
        if (!await reader.send(chunk)) break;
      }
    } finally {
      await reader.close();
    }
  }

  /// Answers [range] with what [read] gives from each place on.
  Future<void> _send(
    HttpRequest request,
    ({int start, int end, bool partial}) range,
    int size,
    String? type,
    Future<List<int>> Function(int from) read,
  ) async {
    final response = request.response
      ..statusCode = range.partial ? HttpStatus.partialContent : HttpStatus.ok
      ..contentLength = range.end - range.start
      ..persistentConnection = false;
    response.headers.set('content-type', type ?? 'application/octet-stream');
    response.headers.set('accept-ranges', 'bytes');
    if (range.partial) {
      response.headers.set(
        'content-range',
        'bytes ${range.start}-${range.end - 1}/$size',
      );
    }
    final reader = await _Reader.of(response);
    try {
      var at = range.start;
      while (at < range.end) {
        // Waiting for the PC, the player may leave.
        final bytes = await Future.any([read(at), reader.gone]);
        if (bytes == null || bytes.isEmpty) break;
        if (!await reader.send(bytes)) break;
        at += bytes.length;
      }
    } finally {
      await reader.close();
    }
  }

  /// The bytes asked for ([end] not included); null: outside the file.
  static ({int start, int end, bool partial})? _rangeOf(
    HttpRequest request,
    int size,
  ) {
    final m = RegExp(
      r'^bytes=(\d*)-(\d*)$',
    ).firstMatch(request.headers.value('range') ?? '');
    if (m == null || (m[1]!.isEmpty && m[2]!.isEmpty)) {
      return (start: 0, end: size, partial: false);
    }
    if (m[1]!.isEmpty) {
      return (start: max(0, size - int.parse(m[2]!)), end: size, partial: true);
    }
    final start = int.parse(m[1]!);
    final end = m[2]!.isEmpty ? size : min(size, int.parse(m[2]!) + 1);
    return start >= end ? null : (start: start, end: end, partial: true);
  }
}

/// The player's end of an answer: knows when it leaves, which the usual
/// [HttpResponse] doesn't tell.
class _Reader {
  _Reader._(this._socket) {
    _socket.listen((_) {}, onDone: _left, onError: (_) => _left());
    unawaited(_socket.done.then((_) => _left(), onError: (_) => _left()));
  }

  static Future<_Reader> of(HttpResponse response) async =>
      _Reader._(await response.detachSocket());

  final Socket _socket;
  final _gone = Completer<List<int>?>();

  /// Done (null) when it leaves.
  Future<List<int>?> get gone => _gone.future;

  void _left() {
    if (!_gone.isCompleted) _gone.complete(null);
  }

  /// Sends [bytes] and waits for it to take them; false if it left.
  Future<bool> send(List<int> bytes) async {
    if (_gone.isCompleted) return false;
    try {
      _socket.add(bytes);
      await Future.any([_socket.flush(), gone]);
    } catch (_) {
      _left();
    }
    return !_gone.isCompleted;
  }

  Future<void> close() async {
    if (!_gone.isCompleted) {
      try {
        await _socket.close();
      } catch (_) {}
    }
    _socket.destroy();
  }
}

/// A song coming whole from the PC, for as long as someone reads it.
class _Arrival {
  _Arrival(http.Client client, Uri source, int maxBytes) {
    unawaited(_fetch(client, source, maxBytes));
  }

  static const patience = Duration(seconds: 10);

  int size = 0;
  int have = 0;
  Uint8List bytes = Uint8List(0);
  String? type;
  Object? error;

  /// No more will come: all here, failed, or nobody wants it.
  bool stopped = false;

  final _ready = Completer<bool>();
  final _finished = Completer<Uint8List?>();
  var _more = Completer<void>();
  StreamSubscription<List<int>>? _sub;
  int _readers = 0;
  Timer? _leaving;

  /// Whether it can be read from here, once the PC answers.
  Future<bool> get ready => _ready.future;

  /// All of it, or null if it didn't get to come.
  Future<Uint8List?> get finished => _finished.future;

  /// Done when there's more, or [stopped].
  Future<void> get more => _more.future;

  Future<void> _fetch(http.Client client, Uri source, int maxBytes) async {
    try {
      final answer = await client
          .send(http.Request('GET', source))
          .timeout(patience);
      final length = answer.contentLength ?? 0;
      if (stopped ||
          answer.statusCode != 200 ||
          length <= 0 ||
          length > maxBytes) {
        unawaited(answer.stream.listen((_) {}).cancel());
        return _end();
      }
      size = length;
      bytes = Uint8List(length);
      type = answer.headers['content-type'];
      _sub = answer.stream.listen(
        (chunk) {
          if (have + chunk.length > size) return _end('longer than it said');
          bytes.setRange(have, have + chunk.length, chunk);
          have += chunk.length;
          _tell();
        },
        onError: _end,
        onDone: () => _end(have < size ? 'cut short' : null),
        cancelOnError: true,
      );
      _ready.complete(true);
    } catch (e) {
      _end(e);
    }
  }

  void _tell() {
    final told = _more;
    _more = Completer();
    told.complete();
  }

  void _end([Object? why]) {
    if (stopped) return;
    stopped = true;
    error = why;
    _leaving?.cancel();
    unawaited(_sub?.cancel());
    if (!_ready.isCompleted) _ready.complete(false);
    _finished.complete(size > 0 && have == size ? bytes : null);
    _tell();
  }

  void stop() => _end('not wanted');

  void enter() {
    _readers++;
    _leaving?.cancel();
  }

  void leave(Duration grace) {
    if (--_readers > 0 || stopped) return;
    _leaving = Timer(grace, stop);
  }
}
