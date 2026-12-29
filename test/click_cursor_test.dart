// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The hand over what can be clicked (Flutter leaves the arrow on desktop).
void main() {
  late TestGesture mouse;

  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme.copyWith(platform: TargetPlatform.windows),
        home: Scaffold(body: child),
      ),
    );
    mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(799, 599));
    addTearDown(mouse.removePointer);
  }

  Future<MouseCursor?> over(WidgetTester tester, Finder what) async {
    await mouse.moveTo(tester.getCenter(what));
    await tester.pump();
    return RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
  }

  testWidgets('every kind of button has it, unless it is off', (tester) async {
    List<Widget> buttons(String on, VoidCallback? tap) => [
      IconButton(onPressed: tap, icon: Text('icon $on')),
      IconButton(
        onPressed: tap,
        // One with its own style keeps it.
        style: IconButton.styleFrom(padding: EdgeInsets.zero),
        icon: Text('styled $on'),
      ),
      TextButton(onPressed: tap, child: Text('text $on')),
      FilledButton(onPressed: tap, child: Text('filled $on')),
      OutlinedButton(onPressed: tap, child: Text('outlined $on')),
      MenuItemButton(onPressed: tap, child: Text('menu $on')),
      Switch(
        key: ValueKey('switch $on'),
        value: true,
        onChanged: tap == null ? null : (_) {},
      ),
      Checkbox(
        key: ValueKey('checkbox $on'),
        value: true,
        onChanged: tap == null ? null : (_) {},
      ),
    ];
    await show(
      tester,
      Wrap(children: [...buttons('on', () {}), ...buttons('off', null)]),
    );
    for (final kind in [
      for (final k in ['icon', 'styled', 'text', 'filled', 'outlined', 'menu'])
        (k, (String on) => find.text('$k $on')),
      for (final k in ['switch', 'checkbox'])
        (k, (String on) => find.byKey(ValueKey('$k $on'))),
    ]) {
      final (name, find) = kind;
      expect(
        await over(tester, find('on')),
        SystemMouseCursors.click,
        reason: name,
      );
      expect(
        await over(tester, find('off')),
        SystemMouseCursors.basic,
        reason: '$name, off',
      );
    }
  });

  testWidgets("a menu's rows have it, also the ones made of a list tile", (
    tester,
  ) async {
    await show(
      tester,
      PopupMenuButton<int>(
        itemBuilder: (_) => const [
          MenuTile(value: 1, child: Text('Plain')),
          MenuTile(value: 2, child: ListTile(title: Text('Tile'))),
          MenuTile(enabled: false, child: Text('Off')),
        ],
      ),
    );
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    expect(await over(tester, find.text('Plain')), SystemMouseCursors.click);
    expect(await over(tester, find.text('Tile')), SystemMouseCursors.click);
    expect(await over(tester, find.text('Off')), SystemMouseCursors.basic);
  });

  test('every InkWell says its cursor: no theme does it for them', () {
    final without = <String>[];
    final ink = RegExp(r'(?<!\w)Ink(Well|Response)\(');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final m in ink.allMatches(text)) {
        var depth = 1, end = m.end;
        while (depth > 0 && end < text.length) {
          if (text[end] == '(') depth++;
          if (text[end] == ')') depth--;
          end++;
        }
        if (!text.substring(m.end, end).contains('mouseCursor:')) {
          final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
          without.add('${file.path}:$line');
        }
      }
    }
    expect(without, isEmpty);
  });
}
