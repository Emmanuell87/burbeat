// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/widgets/song_tile.dart';
import 'package:burbeat/features/search/widgets/search_result_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A connection that always fails, counting the attempts.
class _NoNetwork extends Fake implements HttpClient {
  int attempts = 0;

  @override
  set autoUncompress(bool _) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    attempts++;
    throw const SocketException('no network');
  }
}

void main() {
  Future<void> show(WidgetTester tester, String? url) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.theme,
      home: Center(child: SearchResultArt(url: url, size: 48)),
    ),
  );

  testWidgets('without an image, the placeholder has the artwork size', (
    tester,
  ) async {
    await show(tester, null);
    expect(
      tester.getSize(find.byType(SongArtPlaceholder)),
      const Size.square(48),
    );
  });

  testWidgets('placeholder while loading; a failed load is tried once more', (
    tester,
  ) async {
    final client = _NoNetwork();
    debugNetworkImageHttpClientProvider = () => client;
    try {
      await show(tester, 'https://example.com/a.jpg');
      expect(
        tester.getSize(find.byType(SongArtPlaceholder)),
        const Size.square(48),
      );
      await tester.pump();
      await tester.pump();
      expect(client.attempts, 1);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      await tester.pump();
      expect(client.attempts, 2);

      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(client.attempts, 2);
      expect(
        tester.getSize(find.byType(SongArtPlaceholder)),
        const Size.square(48),
      );
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });
}
