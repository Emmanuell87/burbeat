// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import 'package:burbeat/features/queue/widgets/queue_compact.dart';

import '../../../core/l10n/language.dart';

/// A section header rendered as a sliver (`Now playing`, `Up Next`,
/// `Next from: Queue`).
class QueueSectionHeader extends StatelessWidget {
  const QueueSectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: QueueSectionHeaderContent(title: title, trailing: trailing),
    );
  }
}

/// The visual contents of a section header — usable both inside a
/// [SliverToBoxAdapter] (via [QueueSectionHeader]) and as a plain box widget.
class QueueSectionHeaderContent extends StatelessWidget {
  const QueueSectionHeaderContent({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = QueueCompact.of(context);
    var trailing = this.trailing;
    // Compact: a tighter row, its button too.
    if (compact && trailing != null) {
      trailing = Theme(
        data: theme.copyWith(
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: trailing,
      );
    }
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 6, 8, 2)
          : const EdgeInsets.fromLTRB(16, 12, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: AppTextSize.compactTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Small "Shuffled / Original" badge shown in the Next-from section header.
class ShuffleBadge extends StatelessWidget {
  const ShuffleBadge({super.key, required this.shuffleOn, required this.theme});

  final bool shuffleOn;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          LucideIcons.shuffle,
          size: AppIconSize.small,
          color: shuffleOn
              ? theme.colorScheme.primary
              : theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6),
        ),
        const SizedBox(width: 4),
        Text(
          shuffleOn ? tr.shuffled : tr.originalOrder,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}
