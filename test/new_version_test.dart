// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The notice that a newer Burbeat is out: when GitHub is asked, what counts
// as newer, and how it's shown and closed.

import 'dart:convert';

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/character_life.dart';
import 'package:burbeat/features/updates/state/new_version.dart';
import 'package:burbeat/features/updates/widgets/new_version_card.dart';
import 'package:burbeat/shells/mobile/peeking_character.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'helpers/phone_shell.dart';

void main() {
  late SettingsService settings;
  late DateTime now;
  late List<http.Request> asked;
  late http.Response Function() answer;

  http.Response release(String tag, {List<String>? files}) => http.Response(
    jsonEncode({
      'tag_name': tag,
      'assets': [
        for (final f in files ?? ['Burbeat-setup.exe', 'Burbeat.apk'])
          {'name': f},
      ],
    }),
    200,
  );

  NewVersion make({String current = '1.0.0', String file = '.apk'}) =>
      NewVersion(
        settings: settings,
        current: current,
        file: file,
        clock: () => now,
        client: MockClient((r) async {
          asked.add(r);
          return answer();
        }),
      );

  setUp(() {
    settings = SettingsService.inMemory();
    now = DateTime(2027, 1, 1, 12);
    asked = [];
    answer = () => release('v1.1.0');
  });

  test('newer goes by the numbers, not the letters', () {
    expect(NewVersion.isNewer('1.10.0', '1.9.0'), isTrue);
    expect(NewVersion.isNewer('2.0.0', '1.9.9'), isTrue);
    expect(NewVersion.isNewer('1.0.1', '1.0.0'), isTrue);
    expect(NewVersion.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(NewVersion.isNewer('0.9.9', '1.0.0'), isFalse);
    expect(NewVersion.isNewer('nightly', '1.0.0'), isFalse);
  });

  test(
    'a newer one is told about, and GitHub isn\'t asked twice a day',
    () async {
      final v = make();
      await v.look();
      expect(v.notice, '1.1.0');
      expect(asked.single.url.host, 'api.github.com');

      now = now.add(const Duration(hours: 23));
      await v.look();
      await make().look(); // the app opened again
      expect(asked, hasLength(1));
      expect(make().notice, '1.1.0'); // known without asking

      now = now.add(const Duration(hours: 1));
      await v.look();
      expect(asked, hasLength(2));
    },
  );

  test('closed, it\'s not told again, but the next version is', () async {
    final v = make();
    await v.look();
    await v.dismiss();
    expect(v.notice, isNull);
    expect(v.available, '1.1.0'); // Settings still shows it
    expect(make().notice, isNull);

    now = now.add(const Duration(days: 1));
    answer = () => release('v1.2.0');
    await v.look();
    expect(v.notice, '1.2.0');
  });

  test('once updated there\'s nothing to tell', () async {
    await make().look();
    expect(make(current: '1.1.0').available, isNull);
  });

  test('without a file for this system it isn\'t offered', () async {
    answer = () => release('v1.1.0', files: ['Burbeat-setup.exe']);
    final phone = make();
    await phone.look();
    expect(phone.available, isNull);
  });

  test('none published, or one taken back: nothing', () async {
    final v = make();
    await v.look();
    now = now.add(const Duration(days: 1));
    answer = () => http.Response('{"message":"Not Found"}', 404);
    await v.look();
    expect(v.available, isNull);
  });

  test('no answer: tried again in an hour, keeping what was known', () async {
    final v = make();
    await v.look();
    now = now.add(const Duration(days: 1));
    for (final broken in <http.Response Function()>[
      () => throw http.ClientException('no network'),
      () => http.Response('busy', 503),
      () => http.Response('<html>', 200),
    ]) {
      answer = broken;
      final before = asked.length;
      await v.look();
      await v.look();
      expect(asked, hasLength(before + 1));
      expect(v.notice, '1.1.0');
      now = now.add(const Duration(hours: 1));
    }
  });

  test('the clock moved back doesn\'t stop it for long', () async {
    await make().look();
    now = now.subtract(const Duration(days: 300));
    await make().look();
    expect(asked, hasLength(2));
  });

  testWidgets('the card shows it and closes', (tester) async {
    final v = make();
    Widget app(NewVersion? v) => ChangeNotifierProvider<NewVersion?>.value(
      value: v,
      child: MaterialApp(
        theme: AppTheme.theme,
        home: const Scaffold(body: NewVersionCard()),
      ),
    );
    await tester.pumpWidget(app(v));
    expect(find.text('Download'), findsNothing);

    await tester.runAsync(v.look);
    await tester.pumpAndSettle();
    expect(find.text('Burbeat 1.1.0 is out'), findsOneWidget);
    expect(find.text('You have 1.0.0'), findsOneWidget);

    await tester.tap(find.byTooltip('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Download'), findsNothing);
  });

  group('in the app', () {
    late PhoneShell shell;
    setUpAll(() async => shell = await PhoneShell.create());

    testWidgets('a phone lying down waits: there it would hide the tabs', (
      tester,
    ) async {
      await settings.setLatestVersion('1.1.0');
      await shell.show(tester, newVersion: make());
      expect(find.text('Burbeat 1.1.0 is out'), findsNothing);
    });

    testWidgets('the character gets out of its way', (tester) async {
      await settings.setLatestVersion('1.1.0');
      final v = make();
      await shell.show(tester, size: PhoneShell.portrait, newVersion: v);
      final character = find.descendant(
        of: find.byType(PeekingCharacter),
        matching: find.byType(CharacterLife),
      );
      expect(character, findsNothing);
      await v.dismiss();
      await tester.pumpAndSettle();
      expect(character, findsOneWidget);
    });

    for (final (name, size, desktop) in [
      ('phone', const Size(360, 780), false),
      ('desktop', const Size(1280, 720), true),
      ('desktop, the narrowest', const Size(736, 569), true),
    ]) {
      testWidgets('over the content, whole: $name', (tester) async {
        await settings.setLatestVersion('1.1.0');
        await shell.show(
          tester,
          size: size,
          desktop: desktop,
          newVersion: make(),
        );
        final card = tester.getRect(find.byType(NewVersionCard));
        expect(find.text('Burbeat 1.1.0 is out').hitTestable(), findsOneWidget);
        expect(find.text('Download').hitTestable(), findsOneWidget);
        expect((Offset.zero & size).expandToInclude(card), Offset.zero & size);
      });
    }
  });
}
