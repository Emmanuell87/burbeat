// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/playlists/widgets/playlist_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  Future<void> pumpCover(WidgetTester tester, List<String> art) =>
      tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox.square(
              dimension: 150,
              child: PlaylistCover(art: art, fallbackColor: Colors.teal),
            ),
          ),
        ),
      );

  testWidgets('no artwork shows the colored placeholder icon', (t) async {
    await pumpCover(t, const []);
    expect(find.byIcon(LucideIcons.squareLibrary), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('1–3 artworks show the first one alone', (t) async {
    await pumpCover(t, const ['C:/none/a.jpg', 'C:/none/b.jpg']);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(LucideIcons.squareLibrary), findsNothing);
  });

  testWidgets('4 artworks show a 2×2 mosaic filling the cover', (t) async {
    await pumpCover(t, const [
      'C:/none/a.jpg',
      'C:/none/b.jpg',
      'C:/none/c.jpg',
      'C:/none/d.jpg',
    ]);
    final images = find.byType(Image);
    expect(images, findsNWidgets(4));
    for (final e in images.evaluate()) {
      expect(t.getSize(find.byWidget(e.widget)), const Size(75, 75));
    }
  });
}
