// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'custom_colors.dart';
import 'icon_sizes.dart';
import 'text_styles.dart';

class AppTheme {
  AppTheme._();

  /// Thin rounded scrollbar: neutral at rest (it never competes with the
  /// content), a bit stronger and wider on hover, brand color while dragged.
  static ScrollbarThemeData _scrollbar({
    required Color text,
    required Color brand,
  }) => ScrollbarThemeData(
    thickness: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)
          ? 8
          : 6,
    ),
    radius: const Radius.circular(8),
    crossAxisMargin: 2,
    mainAxisMargin: 4,
    thumbColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.dragged)) return brand;
      if (states.contains(WidgetState.hovered)) {
        return text.withValues(alpha: 0.45);
      }
      return text.withValues(alpha: 0.22);
    }),
  );

  /// Rows with rounded hover/selection, their content 8px inside.
  static const _listTiles = ListTileThemeData(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
    contentPadding: EdgeInsets.symmetric(horizontal: 8),
  );

  /// The app is dark only (no light theme to keep in sync). Built on each
  /// read: some sizes depend on the layout on screen (phone or desktop).
  static ThemeData get theme => _withSizes(_base);

  /// Material's text roles and list rows sized from [AppTextSize], icons
  /// from [AppIconSize] (same colors and weights as Material's defaults).
  static ThemeData _withSizes(ThemeData base) {
    final t = base.textTheme;
    final c = base.colorScheme;
    return base.copyWith(
      iconTheme: base.iconTheme.copyWith(size: AppIconSize.large),
      textTheme: t.copyWith(
        bodyLarge: t.bodyLarge!.copyWith(fontSize: AppTextSize.rowTitle),
        bodyMedium: t.bodyMedium!.copyWith(fontSize: AppTextSize.body),
        bodySmall: t.bodySmall!.copyWith(fontSize: AppTextSize.meta),
        labelLarge: t.labelLarge!.copyWith(fontSize: AppTextSize.body),
        labelSmall: t.labelSmall!.copyWith(fontSize: AppTextSize.tiny),
      ),
      listTileTheme: _listTiles.copyWith(
        titleTextStyle: t.bodyLarge!.copyWith(
          fontSize: AppTextSize.rowTitle,
          color: c.onSurface,
        ),
        subtitleTextStyle: t.bodyMedium!.copyWith(
          fontSize: AppTextSize.rowSubtitle,
          color: c.onSurfaceVariant,
        ),
      ),
    );
  }

  /// The hand over what can be clicked, as in a browser: Flutter leaves the
  /// arrow on desktop. Not for [InkWell]s, which take no theme: each has its
  /// own (test/click_cursor_test.dart looks for the ones without it).
  static const _hand = WidgetStateMouseCursor.clickable;
  static const _handOnButtons = ButtonStyle(mouseCursor: _hand);

  static final ThemeData _base = ThemeData(
    iconButtonTheme: const IconButtonThemeData(style: _handOnButtons),
    textButtonTheme: const TextButtonThemeData(style: _handOnButtons),
    filledButtonTheme: const FilledButtonThemeData(style: _handOnButtons),
    outlinedButtonTheme: const OutlinedButtonThemeData(style: _handOnButtons),
    elevatedButtonTheme: const ElevatedButtonThemeData(style: _handOnButtons),
    menuButtonTheme: const MenuButtonThemeData(style: _handOnButtons),
    popupMenuTheme: const PopupMenuThemeData(mouseCursor: _hand),
    checkboxTheme: const CheckboxThemeData(mouseCursor: _hand),
    switchTheme: const SwitchThemeData(mouseCursor: _hand),
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF6A1B9A),
      brightness: Brightness.dark,
    ),
    useMaterial3: true,
    listTileTheme: _listTiles,
    // Near black with a hint of the brand purple; panels are lighter cards.
    scaffoldBackgroundColor: const Color(0xFF09080B),
    scrollbarTheme: _scrollbar(
      text: Colors.white,
      brand: const Color(0xFF9C27B0),
    ),
    extensions: const [
      CustomColors(
        brand: Color(0xFF9C27B0),
        secondary: Color(0xFFE1BEE7),
        background: Color(0xFF09080B),
        panel: Color(0xFF17151B),
        surface: Color(0xFF1E1E1E),
        success: Color(0xFF66BB6A),
        danger: Color(0xFFEF5350),
        textPrimary: Colors.white,
        textSecondary: Colors.grey,
      ),
    ],
  );
}
