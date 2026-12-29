// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/offer_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 174: the side panel of a phone lying down.
  for (final (width, row) in [(174.0, false), (344.0, true), (560.0, true)]) {
    testWidgets('it fits and its buttons work, $width wide', (tester) async {
      final pressed = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: Align(
            child: SizedBox(
              width: width,
              child: OfferCard(
                icon: Icons.computer,
                title: 'Playing on a computer with a long name',
                subtitle: 'A song with a long title too · 1:27',
                action: 'Continue here',
                onAction: () => pressed.add('action'),
                onClose: () => pressed.add('close'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Continue here'));
      await tester.tap(find.byTooltip('Not now'));
      expect(pressed, ['action', 'close']);
      final title = tester.getRect(find.textContaining('Playing on'));
      final button = tester.getRect(find.byType(FilledButton));
      expect(button.left > title.right, row);
    });
  }
}
