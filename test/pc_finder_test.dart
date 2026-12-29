// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/network/pc_finder.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// A PC in the network (this one): what it answers to each ask.
Future<RawDatagramSocket> pc(Object? Function(Map ask) answer) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(socket.close);
  socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final d = socket.receive();
    if (d == null) return;
    final told = answer(jsonDecode(utf8.decode(d.data)) as Map);
    if (told == null) return;
    socket.send(utf8.encode(jsonEncode(told)), d.address, d.port);
  });
  return socket;
}

void main() {
  final hash = '${sha256.convert(utf8.encode('key'))}';

  PcFinder finder(RawDatagramSocket at) => PcFinder(
    port: at.port,
    askAt: ['127.0.0.1'],
    patience: const Duration(milliseconds: 400),
  );

  Map<String, Object?> here(Map ask, {int port = 43827}) => {
    'burbeat': 'here',
    'nonce': ask['nonce'],
    'port': port,
  };

  test('the same proof the server gives (tests/test_sharing.py)', () {
    expect(PcFinder.whoIs(hash), '37fd7b135e99baba');
    expect(
      PcFinder.proofOf(hash, '0123456789abcdef', '192.168.1.20', 43827),
      '9dbd48b21898b0e6d652111cf26ebea4aa82be04fc3f7341d371b5a1741c89ec',
    );
  });

  test('its own PC, by the proof; the key is never sent', () async {
    final asks = <Map>[];
    final mine = await pc((ask) {
      asks.add(ask);
      return {
        ...here(ask),
        'proof': PcFinder.proofOf(
          hash,
          ask['nonce'] as String,
          '127.0.0.1',
          43827,
        ),
      };
    });
    expect(await finder(mine).find('key'), 'http://127.0.0.1:43827');
    expect(asks.first['who'], PcFinder.whoIs(hash));
    expect('$asks', isNot(contains(hash)));
  });

  test('not one that only says it is', () async {
    String good(Map ask, {String host = '127.0.0.1', int port = 43827}) =>
        PcFinder.proofOf(hash, ask['nonce'] as String, host, port);
    for (final lie in <Object? Function(Map)>[
      here,
      (ask) => {...here(ask), 'proof': 'x'},
      // The real one's, passed on by another machine.
      (ask) => {...here(ask), 'proof': good(ask, host: '192.168.1.20')},
      (ask) => {...here(ask, port: 1), 'proof': good(ask)},
      (ask) => {...here(ask), 'nonce': 'before', 'proof': good(ask)},
      (ask) => {...here(ask), 'port': 'x', 'proof': good(ask)},
      (ask) => 'here',
      (ask) => null,
    ]) {
      expect(await finder(await pc(lie)).find('key'), isNull);
    }
  });

  test('the ones that show a code, by name', () async {
    final one = await pc((ask) {
      expect(ask.containsKey('who'), isFalse);
      return {...here(ask), 'name': 'DESK'};
    });
    expect(await finder(one).showingCode(), [
      (address: '127.0.0.1:43827', name: 'DESK'),
    ]);
    expect(await finder(await pc((_) => null)).showingCode(), isEmpty);
  });

  test('home networks', () {
    for (final a in ['192.168.1.20']) {
      expect(PcFinder.isAtHome(a), isTrue, reason: a);
    }
    for (final a in ['100.64.0.5', '8.8.8.8', '127.0.0.1', '172.40.1.1', '']) {
      expect(PcFinder.isAtHome(a), isFalse, reason: a);
    }
  });
}
