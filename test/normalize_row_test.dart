// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/settings/state/playback_settings.dart';
import 'package:burbeat/features/settings/widgets/playback_settings_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('one row: Off, or the level every song is brought to', (
    tester,
  ) async {
    final prefs = PlaybackSettings(SettingsService.inMemory());
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: prefs,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: PlaybackRows()),
        ),
      ),
    );
    expect(prefs.normalizeVolume, isTrue);
    expect(find.text('All songs equal, like most apps'), findsOneWidget);

    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(prefs.normalizeVolume, isFalse);
    expect(find.text('Each song as it came'), findsOneWidget);

    // A level turns it back on, at that level.
    await tester.tap(find.text('Loud'));
    await tester.pumpAndSettle();
    expect(prefs.normalizeVolume, isTrue);
    expect(prefs.loudness, Loudness.loud);
    expect(find.text('All songs equal, louder'), findsOneWidget);
  });
}
