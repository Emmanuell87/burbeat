// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/language.dart';
import '../theme/custom_colors.dart';

/// A card that offers something over the bottom of the app: what it is, a
/// button to take it and an X to let it go. Where it's narrow (the side panel
/// of a phone lying down) the button goes under the text.
class OfferCard extends StatelessWidget {
  const OfferCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onAction,
    required this.onClose,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// The button's text.
  final String action;
  final VoidCallback onAction;
  final VoidCallback onClose;

  /// Being done: a ring instead of the button.
  final bool busy;

  /// The narrowest with everything in a row.
  static const double _rowFrom = 300;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: colors.textSecondary, fontSize: 12),
        ),
      ],
    );
    final button = busy
        ? const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        : FilledButton(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: onAction,
            child: Text(action, maxLines: 1, overflow: TextOverflow.ellipsis),
          );
    final close = IconButton(
      tooltip: tr.notNow,
      visualDensity: VisualDensity.compact,
      onPressed: onClose,
      icon: Icon(LucideIcons.x, size: 18, color: colors.textSecondary),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Color.alphaBlend(
          colors.brand.withValues(alpha: 0.18),
          colors.surface,
        ),
        borderRadius: BorderRadius.circular(10),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= _rowFrom
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Icon(icon, size: 20, color: colors.brand),
                      const SizedBox(width: 12),
                      Expanded(child: texts),
                      const SizedBox(width: 8),
                      button,
                      close,
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      texts,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(child: button),
                          close,
                        ],
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
