// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../utils/logging.dart';

/// Finds the PC in the network by asking everyone in it where Burbeat is
/// (the server's shared/sharing.py answers): a router gives the PC another
/// address now and then, and nobody should have to type it.
class PcFinder {
  PcFinder({
    this.port = 43817,
    List<String>? askAt,
    this.patience = const Duration(seconds: 2),
  }) : _askAt = askAt;

  /// Where the PC listens for it.
  final int port;

  /// Asked instead of everyone (tests).
  final List<String>? _askAt;
  final Duration patience;

  /// The PCs that show a pairing code now.
  Future<List<({String address, String name})>> showingCode() async {
    final found = <String, String>{};
    await _ask({}, const [], (from, told, _) {
      final name = told['name'];
      if (name is String) found['$from:${told['port']}'] = name;
      return false;
    });
    return [for (final e in found.entries) (address: e.key, name: e.value)];
  }

  /// Where the PC this phone paired with is ([key]: what it got then), also
  /// asking at the addresses it had ([known], "host:port"). Null: it
  /// doesn't answer. What answers proves it's that PC, without the key ever
  /// being sent.
  Future<String?> find(String key, {List<String> known = const []}) async {
    final hash = '${sha256.convert(utf8.encode(key))}';
    String? found;
    await _ask({'who': whoIs(hash)}, known, (from, told, nonce) {
      final port = told['port'] as int;
      if (told['proof'] != proofOf(hash, nonce, from, port)) return false;
      found = 'http://$from:$port';
      return true;
    });
    return found;
  }

  static String whoIs(String keyHash) =>
      '${sha256.convert(utf8.encode('burbeat $keyHash'))}'.substring(0, 16);

  static String proofOf(String keyHash, String nonce, String host, int port) =>
      '${Hmac(sha256, utf8.encode(keyHash)).convert(utf8.encode('$nonce|$host|$port'))}';

  /// Asks a few times (a datagram can get lost) until [heard] says it's
  /// enough, or for [patience].
  Future<void> _ask(
    Map<String, Object?> more,
    List<String> known,
    bool Function(String from, Map told, String nonce) heard,
  ) async {
    final random = Random.secure();
    final nonce = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    final ask = utf8.encode(
      jsonEncode({'burbeat': 'where', 'nonce': nonce, ...more}),
    );
    RawDatagramSocket? socket;
    final timers = <Timer>[];
    try {
      final to = _askAt ?? await _everyone(known);
      final s = socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
      );
      s.broadcastEnabled = true;
      final enough = Completer<void>();
      s.listen((event) {
        if (event != RawSocketEvent.read) return;
        while (true) {
          final d = s.receive();
          if (d == null) return;
          final told = _read(d.data, nonce);
          if (told == null || enough.isCompleted) continue;
          if (heard(d.address.address, told, nonce)) enough.complete();
        }
      }, onError: (Object e) {}); // a network that's gone, one of several
      void send() {
        for (final host in to) {
          try {
            s.send(ask, InternetAddress(host), port);
          } catch (_) {} // no way there from this network
        }
      }

      send();
      for (final part in const [0.2, 0.5]) {
        timers.add(Timer(patience * part, send));
      }
      await enough.future.timeout(patience, onTimeout: () {});
    } catch (e) {
      logW('[Finder] $e');
    } finally {
      for (final t in timers) {
        t.cancel();
      }
      socket?.close();
    }
  }

  static Map? _read(List<int> data, String nonce) {
    try {
      final told = jsonDecode(utf8.decode(data));
      if (told is! Map || told['burbeat'] != 'here') return null;
      final port = told['port'];
      return told['nonce'] == nonce && port is int && port > 0 && port < 65536
          ? told
          : null;
    } catch (_) {
      return null;
    }
  }

  /// Everyone in each network this device is in, and [known].
  static Future<List<String>> _everyone(List<String> known) async {
    final to = <String>{'255.255.255.255'};
    for (final card in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    )) {
      for (final a in card.addresses) {
        final parts = a.address.split('.');
        if (isAtHome(a.address)) to.add('${parts.take(3).join('.')}.255');
      }
    }
    for (final address in known) {
      final host = address.split(':').first;
      if (InternetAddress.tryParse(host) != null) to.add(host);
    }
    return [...to];
  }

  /// Whether [address] is one a home router gives.
  static bool isAtHome(String address) {
    final p = address.split('.').map(int.tryParse).toList();
    return p.length == 4 &&
        (p[0] == 10 ||
            p[0] == 192 && p[1] == 168 ||
            p[0] == 172 && (p[1] ?? 0) >= 16 && (p[1] ?? 0) < 32);
  }
}
