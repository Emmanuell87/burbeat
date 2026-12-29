// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';

/// A row of a Settings card.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.trailing,
    this.trailingWidget,
    this.onTap,
    this.selected = false,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? trailing;

  /// A control at the end (a switch, a choice), after [trailing].
  final Widget? trailingWidget;
  final VoidCallback? onTap;

  /// The one open beside the list: in the accent, like the sidebar's.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final accent = Theme.of(context).colorScheme.primary;
    final row = InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: selected ? accent : colors.textPrimary,
                        fontSize: AppTextSize.rowTitle,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: AppTextSize.rowSubtitle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                Text(
                  trailing!,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: AppTextSize.body,
                  ),
                ),
              ],
              if (trailingWidget != null) ...[
                const SizedBox(width: 12),
                trailingWidget!,
              ],
            ],
          ),
        ),
      ),
    );
    if (!selected) return row;
    return Ink(color: accent.withValues(alpha: 0.12), child: row);
  }
}

class SettingsRowIcon extends StatelessWidget {
  const SettingsRowIcon(this.icon, {super.key, this.selected = false});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Icon(
      icon,
      size: AppIconSize.touch,
      color: selected
          ? Theme.of(context).colorScheme.primary
          : colors.textSecondary,
    );
  }
}
