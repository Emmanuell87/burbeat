// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

class CustomColors extends ThemeExtension<CustomColors> {
  final Color brand;
  final Color secondary;

  /// Window background: what the panels sit on (also the player bar).
  final Color background;

  /// Panels (sidebar, content, queue): rounded cards over [background].
  final Color panel;
  final Color surface;
  final Color success;
  final Color danger;
  final Color textPrimary;
  final Color textSecondary;

  const CustomColors({
    required this.brand,
    required this.secondary,
    required this.background,
    required this.panel,
    required this.surface,
    required this.success,
    required this.danger,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  CustomColors copyWith({
    Color? brand,
    Color? secondary,
    Color? background,
    Color? panel,
    Color? surface,
    Color? success,
    Color? danger,
    Color? textPrimary,
    Color? textSecondary,
  }) {
    return CustomColors(
      brand: brand ?? this.brand,
      secondary: secondary ?? this.secondary,
      background: background ?? this.background,
      panel: panel ?? this.panel,
      surface: surface ?? this.surface,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
    );
  }

  @override
  CustomColors lerp(ThemeExtension<CustomColors>? other, double t) {
    if (other is! CustomColors) return this;
    return CustomColors(
      brand: Color.lerp(brand, other.brand, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      background: Color.lerp(background, other.background, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
    );
  }
}
