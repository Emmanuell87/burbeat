// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/search/data/search_history.dart';
import 'package:burbeat/features/search/data/search_suggestions.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/search/widgets/search_dropdown.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late SettingsService settings;

  setUp(() => settings = SettingsService.inMemory());

  group('SearchHistory', () {
    test('most recent first, case-insensitive dedupe moves to top', () {
      final h = SearchHistory(settings)
        ..add('zoe azul')
        ..add('Room Nine')
        ..add('  Zoe Azul  ');
      expect(h.items, ['Zoe Azul', 'Room Nine']);
    });

    test('keeps at most maxItems and ignores blanks', () {
      final h = SearchHistory(settings)..add('   ');
      for (var i = 0; i < SearchHistory.maxItems + 3; i++) {
        h.add('q$i');
      }
      expect(h.items.length, SearchHistory.maxItems);
      expect(h.items.first, 'q${SearchHistory.maxItems + 2}');
    });

    test('persists across instances', () {
      SearchHistory(settings)
        ..add('one')
        ..add('two');
      expect(SearchHistory(settings).items, ['two', 'one']);
    });

    test('matching filters by contained text; empty shows all', () {
      final h = SearchHistory(settings)
        ..add('The Postcards')
        ..add('Room Nine')
        ..add('Blue Door');
      expect(h.matching(''), ['Blue Door', 'Room Nine', 'The Postcards']);
      expect(h.matching('ue'), ['Blue Door']);
      expect(h.matching('OOM'), ['Room Nine']);
    });

    test('remove and clear persist', () {
      final h = SearchHistory(settings)
        ..add('a1')
        ..add('b2')
        ..remove('A1');
      expect(SearchHistory(settings).items, ['b2']);
      h.clear();
      expect(SearchHistory(settings).items, isEmpty);
    });
  });

  group('SearchSuggestions', () {
    test('keeps the suggested songs with the texts, and clears both', () {
      fakeAsync((async) {
        const song = SearchResult(
          youtubeId: 'abc123',
          title: 'Harbor',
          author: 'Lanterns',
          duration: 0,
          plays: '2.4B plays',
        );
        final s = SearchSuggestions.withSongs(
          (q) async => (texts: ['$q one'], songs: [song]),
        );
        s.update('colplay');
        async.elapse(const Duration(milliseconds: 300));
        expect(s.items, ['colplay one']);
        expect(s.songs.single.title, 'Harbor');

        s.clear();
        expect(s.items, isEmpty);
        expect(s.songs, isEmpty);
      });
    });

    test('debounces and only asks for the last text', () {
      fakeAsync((async) {
        final asked = <String>[];
        final s = SearchSuggestions((q) async {
          asked.add(q);
          return ['$q one'];
        });
        s
          ..update('h')
          ..update('ha')
          ..update('har');
        async.elapse(const Duration(milliseconds: 100));
        expect(asked, isEmpty, reason: 'still typing');
        async.elapse(const Duration(milliseconds: 300));
        expect(asked, ['har']);
        expect(s.items, ['har one']);
      });
    });

    test('a slow answer for an old query never replaces a newer one', () {
      fakeAsync((async) {
        final s = SearchSuggestions((q) async {
          // "slow" answers after 1s, everything else after 10ms.
          await Future<void>.delayed(
            Duration(milliseconds: q == 'slow' ? 1000 : 10),
          );
          return ['$q result'];
        });
        s.update('slow');
        async.elapse(const Duration(milliseconds: 300)); // request sent
        s.update('fast');
        async.elapse(const Duration(seconds: 2)); // both answered
        expect(s.items, ['fast result']);
      });
    });

    test('empty text clears and drops answers in flight', () {
      fakeAsync((async) {
        final s = SearchSuggestions((q) async {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          return ['$q result'];
        });
        s.update('abc');
        async.elapse(const Duration(milliseconds: 300));
        s.update('');
        async.elapse(const Duration(seconds: 1));
        expect(s.items, isEmpty);
      });
    });
  });

  group('SearchDropdown', () {
    const colors = CustomColors(
      brand: Colors.green,
      secondary: Colors.teal,
      background: Colors.black,
      panel: Colors.black87,
      surface: Colors.grey,
      success: Colors.green,
      danger: Colors.red,
      textPrimary: Colors.white,
      textSecondary: Colors.white70,
    );

    Future<List<String>> pump(
      WidgetTester t,
      SearchHistory h, {
      String query = '',
      List<String> suggested = const [],
    }) async {
      final selected = <String>[];
      final suggestions = SearchSuggestions(
        (_) async => suggested,
        debounce: Duration.zero,
      );
      addTearDown(suggestions.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchDropdown(
              library: LibraryModel(settings),
              history: h,
              suggestions: suggestions,
              query: TextEditingController(text: query),
              width: 400,
              colors: colors,
              onSelected: selected.add,
              onPlay: (_) {},
              onSeeAll: () {},
            ),
          ),
        ),
      );
      if (suggested.isNotEmpty) {
        suggestions.update(query.isEmpty ? 'x' : query);
        await t.pump(const Duration(milliseconds: 10));
        await t.pump();
      }
      return selected;
    }

    testWidgets('tap selects; × removes the row right away', (t) async {
      final h = SearchHistory(settings)
        ..add('first')
        ..add('second');
      final selected = await pump(t, h);

      await t.tap(find.text('first'));
      expect(selected, ['first']);

      await t.tap(find.byTooltip('Remove from history').first); // "second"
      await t.pump();
      expect(find.text('second'), findsNothing);
      expect(h.items, ['first']);
    });

    testWidgets('clear history empties the dropdown', (t) async {
      final h = SearchHistory(settings)..add('x query');
      await pump(t, h);
      await t.tap(find.text('Clear history'));
      await t.pump();
      expect(find.text('Recent searches'), findsNothing);
    });

    testWidgets('filters by the typed query', (t) async {
      final h = SearchHistory(settings)
        ..add('The Postcards')
        ..add('Room Nine');
      await pump(t, h, query: 'room');
      expect(find.text('Room Nine'), findsOneWidget);
      expect(find.text('The Postcards'), findsNothing);
    });

    testWidgets(
      'shows suggestions below recent ones, without duplicates, and even '
      'when no recent search matches',
      (t) async {
        final h = SearchHistory(settings)..add('zoe azul');
        final selected = await pump(
          t,
          h,
          query: 'zoe',
          suggested: ['Zoe Azul', 'zoe aztlan'],
        );
        expect(find.text('zoe azul'), findsOneWidget); // recent
        expect(find.text('Zoe Azul'), findsNothing); // duplicate dropped
        expect(find.text('zoe aztlan'), findsOneWidget); // suggestion

        await t.tap(find.text('zoe aztlan'));
        expect(selected, ['zoe aztlan']);

        // Suggestions alone still open the dropdown.
        h.clear();
        await t.pump();
        expect(find.text('zoe aztlan'), findsOneWidget);
        expect(find.text('Recent searches'), findsNothing);
      },
    );
  });
}
