// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/l10n/language.dart';
import 'package:burbeat/core/l10n/strings_es.dart';
import 'package:burbeat/core/network/youtube_refusal.dart';
import 'package:burbeat/core/ui/message_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => Text(tr.settings);
}

void main() {
  tearDown(() => AppLanguage.current.value = AppLanguage.english);

  test('English until another is chosen, and it is remembered', () async {
    final settings = SettingsService.inMemory();
    AppLanguage.load(settings);
    expect(tr.settings, 'Settings');

    WidgetsFlutterBinding.ensureInitialized();
    await AppLanguage.spanish.choose(settings);
    expect(tr.settings, 'Ajustes');

    AppLanguage.current.value = AppLanguage.english;
    AppLanguage.load(settings);
    expect(AppLanguage.current.value, AppLanguage.spanish);
    expect(AppLanguage.byCode('xx'), AppLanguage.english);
  });

  testWidgets('changing it rewrites even constant widgets', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Title()));
    expect(find.text('Settings'), findsOneWidget);
    await AppLanguage.spanish.choose(SettingsService.inMemory());
    await tester.pump();
    expect(find.text('Ajustes'), findsOneWidget);
  });

  test('where the queue comes from is kept in English, shown in Spanish', () {
    AppLanguage.current.value = AppLanguage.spanish;
    const es = StringsEs();
    expect(placeShown((kind: 'Home', name: 'Most played')), (
      kind: es.home,
      name: es.mostPlayed,
    ));
    // A playlist's own name stays.
    expect(placeShown((kind: 'Playlist', name: 'Songs')).name, 'Songs');
  });

  for (final language in AppLanguage.values) {
    testWidgets('${language.label}: the block says why when asked', (
      tester,
    ) async {
      AppLanguage.current.value = language;
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(messageBar(YoutubeRefusal.blocked.message('X')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.why));
      await tester.pumpAndSettle();
      expect(find.text(tr.youtubeBlockedTitle), findsOneWidget);
      expect(find.text(tr.youtubeBlocked), findsNothing);
      await tester.tap(find.text(tr.gotIt));
      await tester.pumpAndSettle();
      expect(find.text(tr.youtubeBlockedTitle), findsNothing);

      // The others are plain.
      messenger.showSnackBar(messageBar(YoutubeRefusal.age.message('X')));
      await tester.pumpAndSettle();
      expect(find.text(tr.songForAdults('"X"')), findsOneWidget);
      expect(find.text(tr.why), findsNothing);
    });
  }

  test('a reason this version does not know counts as none', () {
    expect(YoutubeRefusal.byName('blocked'), YoutubeRefusal.blocked);
    expect(YoutubeRefusal.byName('new'), isNull);
    expect(YoutubeRefusal.byName(null), isNull);
  });
}
