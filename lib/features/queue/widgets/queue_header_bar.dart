// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/features/queue/state/queue_panel.model.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import '../../../core/l10n/language.dart';

/// Top toolbar of the queue panel: title + close.
class QueueHeaderBar extends StatelessWidget {
  const QueueHeaderBar({super.key, this.showClose = true});

  /// The ✕ that closes the desktop's queue panel (the phone's queue sheet
  /// closes by dragging it down or tapping outside it).
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                tr.queue,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: AppTextSize.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (showClose)
              IconButton(
                tooltip: tr.close,
                onPressed: () => context.read<QueuePanelModel>().toggle(),
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.x, size: AppIconSize.action),
              ),
          ],
        ),
      ),
    );
  }
}
