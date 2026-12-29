// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/features/library/widgets/library_toolbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum _Sort { a, b }

const _colors = CustomColors(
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

class _Harness {
  final controller = TextEditingController();
  final focus = FocusNode();
  final filters = <String>[];
  final sorts = <(_Sort, bool)>[];
  var actions = 0;

  Future<void> pump(WidgetTester t, {double width = 600}) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            Center(
              child: SizedBox(
                width: width,
                child: LibraryToolbar<_Sort>(
                  colors: _colors,
                  actionIcon: Icons.shuffle,
                  actionLabel: 'Shuffle all',
                  onAction: () => actions++,
                  count: '12 songs',
                  filterController: controller,
                  filterFocusNode: focus,
                  filterHint: 'Filter library…',
                  onFilterChanged: filters.add,
                  sort: _Sort.a,
                  ascending: false,
                  sortOptions: const [
                    (
                      value: _Sort.a,
                      label: 'Date added',
                      ascendingByDefault: false,
                    ),
                    (value: _Sort.b, label: 'Title', ascendingByDefault: true),
                  ],
                  onSort: (sort, ascending) => sorts.add((sort, ascending)),
                ),
              ),
            ),
            // Somewhere else to move the focus to.
            const TextField(key: ValueKey('other')),
          ],
        ),
      ),
    ),
  );
}

Finder get _field => find.byType(TextField).first;
bool _fieldShown(WidgetTester t) =>
    find.widgetWithText(TextField, 'Filter library…').evaluate().isNotEmpty;

void main() {
  testWidgets('shows action, count and sort; the filter starts folded', (
    t,
  ) async {
    final h = _Harness();
    await h.pump(t);
    expect(find.text('Shuffle all'), findsOneWidget);
    expect(find.text('12 songs'), findsOneWidget);
    expect(find.text('Date added'), findsOneWidget);
    expect(_fieldShown(t), isFalse);

    await t.tap(find.text('Shuffle all'));
    expect(h.actions, 1);
  });

  testWidgets('its button unfolds the filter, focused; nothing there looks '
      'like a search', (t) async {
    final h = _Harness();
    await h.pump(t);
    expect(find.byIcon(LucideIcons.search), findsNothing);
    await t.tap(find.text('Filter'));
    await t.pumpAndSettle();
    expect(_fieldShown(t), isTrue);
    expect(h.focus.hasFocus, isTrue);
    expect(find.text('12 songs'), findsNothing);
    expect(find.byIcon(LucideIcons.search), findsNothing);
  });

  testWidgets('Ctrl+F unfolds it too', (t) async {
    final h = _Harness();
    await h.pump(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(_fieldShown(t), isTrue);
    expect(h.focus.hasFocus, isTrue);
  });

  testWidgets('folds back when it loses focus empty, not with text', (t) async {
    final h = _Harness();
    await h.pump(t);
    await t.tap(find.byTooltip('Filter (Ctrl+F)'));
    await t.pumpAndSettle();

    await t.enterText(_field, 'zoe');
    expect(h.filters.last, 'zoe');
    await t.tap(find.byKey(const ValueKey('other')));
    await t.pumpAndSettle();
    expect(_fieldShown(t), isTrue, reason: 'holds text, so it stays');

    await t.tap(_field);
    await t.enterText(_field, '');
    await t.tap(find.byKey(const ValueKey('other')));
    await t.pumpAndSettle();
    expect(_fieldShown(t), isFalse);
    expect(find.text('12 songs'), findsOneWidget);
  });

  testWidgets('Esc clears and closes the filter', (t) async {
    final h = _Harness();
    await h.pump(t);
    await t.tap(find.byTooltip('Filter (Ctrl+F)'));
    await t.pumpAndSettle();
    await t.enterText(_field, 'zoe');

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(_fieldShown(t), isFalse);
    expect(h.controller.text, isEmpty);
    expect(h.filters.last, '');
  });

  testWidgets('a new criterion starts in its natural direction', (t) async {
    final h = _Harness();
    await h.pump(t);
    await t.tap(find.text('Date added'));
    await t.pumpAndSettle();
    await t.tap(find.text('Title'));
    await t.pumpAndSettle();
    expect(h.sorts, [(_Sort.b, true)]);
  });

  testWidgets('picking the current criterion again flips its direction', (
    t,
  ) async {
    final h = _Harness();
    await h.pump(t);
    await t.tap(find.text('Date added'));
    await t.pumpAndSettle();
    // Only the current criterion shows a direction (descending here).
    expect(find.byIcon(LucideIcons.arrowDown), findsNWidgets(2));
    await t.tap(find.text('Date added').last); // the menu row
    await t.pumpAndSettle();
    expect(h.sorts, [(_Sort.a, true)]);
  });

  testWidgets('the filter sits right next to the sort', (t) async {
    final h = _Harness();
    await h.pump(t);
    final search = t.getRect(find.byTooltip('Filter (Ctrl+F)'));
    final sort = t.getRect(find.byTooltip('Sort: Date added, descending'));
    expect(sort.left - search.right, lessThanOrEqualTo(8));
  });

  testWidgets('narrow: action, filter and sort show only icons', (t) async {
    final h = _Harness();
    await h.pump(t, width: 360);
    expect(find.text('Shuffle all'), findsNothing);
    expect(find.byTooltip('Shuffle all'), findsOneWidget);
    expect(find.text('Filter'), findsNothing);
    expect(find.byTooltip('Filter (Ctrl+F)'), findsOneWidget);
    expect(find.text('Date added'), findsNothing);
    expect(find.byTooltip('Sort: Date added, descending'), findsOneWidget);
    expect(find.text('12 songs'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
