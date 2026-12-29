// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../theme/custom_colors.dart';
import '../theme/icon_sizes.dart';
import '../theme/text_styles.dart';

/// One choice of an options sheet.
class SheetOption {
  const SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;

  /// Runs once the sheet has closed.
  final VoidCallback onTap;

  /// Destructive (delete, remove): shown in red.
  final bool danger;
}

/// The phone's menus: a sheet from the bottom with [header] (a song's
/// artwork and names, a playlist's name) over a line, then one row per
/// option. Choosing one closes the sheet, then runs it. It closes by
/// dragging it down, tapping above it, or back.
///
/// When the options don't fit (a phone in landscape) they scroll under the
/// header, which stays put.
Future<void> showOptionsSheet(
  BuildContext context, {
  required Widget header,
  required List<SheetOption> options,
}) {
  final colors = Theme.of(context).extension<CustomColors>()!;
  return showModalBottomSheet<void>(
    context: context,
    // As tall as its options, never cut at half the screen.
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: colors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: header,
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: colors.textSecondary.withValues(alpha: 0.15),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in options)
                      _OptionRow(
                        option: option,
                        onChosen: () {
                          Navigator.of(sheetContext).pop();
                          option.onTap();
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A sheet header with just a title and an optional second line (a
/// playlist's name and its song count).
class SheetTitleHeader extends StatelessWidget {
  const SheetTitleHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: AppTextSize.title,
            fontWeight: FontWeight.w500,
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
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.onChosen});

  final SheetOption option;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final color = option.danger ? colors.danger : colors.textPrimary;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onChosen,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(option.icon, size: AppIconSize.touch, color: color),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  option.label,
                  style: TextStyle(color: color, fontSize: AppTextSize.title),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
