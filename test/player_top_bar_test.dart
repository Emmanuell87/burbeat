// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/player/state/artwork_panel.model.dart';
import 'package:burbeat/features/player/widgets/player_view/parts/player_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  final noop = PlayerMenuActions(
    addToQueue: (_) {},
    addToPlaylist: (_) {},
    removeFromPlaylist: (_, _) {},
    editMetadata: (_) {},
    addToLibrary: (_) {},
    download: (_) {},
  );

  Future<ArtworkPanelModel> pump(WidgetTester t, {required bool lyrics}) async {
    final panel = ArtworkPanelModel()..setLyrics(lyrics);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: panel,
        child: MaterialApp(
          home: Scaffold(
            body: PlayerTopBar(
              fg: Colors.white,
              accent: Colors.orange,
              actions: noop,
            ),
          ),
        ),
      ),
    );
    return panel;
  }

  testWidgets('"Show artwork" is hidden in the artwork view', (t) async {
    await pump(t, lyrics: false);
    expect(find.byTooltip('Show artwork'), findsNothing);
    expect(find.byTooltip('More options'), findsOneWidget);
  });

  testWidgets('"Show artwork" returns to the artwork view', (t) async {
    final panel = await pump(t, lyrics: true);
    panel.setOpenedByLyrics(true);

    await t.tap(find.byTooltip('Show artwork'));
    await t.pump();

    expect(panel.showLyrics, isFalse);
    expect(
      panel.openedByLyrics,
      isFalse,
      reason: 'the lyrics button must toggle again, not close the player',
    );
    expect(find.byTooltip('Show artwork'), findsNothing);
  });
}
