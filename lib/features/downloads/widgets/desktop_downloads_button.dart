// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../state/song_downloads.dart';
import 'downloads_panel.dart';

/// The desktop top bar's downloads button: there only while songs the user
/// asked for download, its ring filling with the current one's progress and
/// a badge with how many. Clicking it drops the list of them under it
/// ([DownloadsSheet]); a click outside, or nothing left, closes it.
class DesktopDownloadsButton extends StatefulWidget {
  const DesktopDownloadsButton({super.key});

  static const double _size = 32;
  static const double _listWidth = 340;

  @override
  State<DesktopDownloadsButton> createState() => _DesktopDownloadsButtonState();
}

class _DesktopDownloadsButtonState extends State<DesktopDownloadsButton> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final (count, progress) = context.select<SongDownloads, (int, double?)>((
      d,
    ) {
      final items = d.items;
      final first = items.firstOrNull;
      return (
        items.length,
        first?.status == DownloadStatus.downloading ? first!.progress : null,
      );
    });
    if (count == 0) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<CustomColors>()!;
    const size = DesktopDownloadsButton._size;

    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(
        -DesktopDownloadsButton._listWidth + size,
        6,
      ),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.panel),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: DesktopDownloadsButton._listWidth,
          child: DownloadsSheet(compact: true, onEmpty: _menu.close),
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: tr.downloads,
        child: Badge(
          label: Text('$count'),
          backgroundColor: colors.brand,
          textColor: Colors.white,
          offset: const Offset(4, -4),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () => menu.isOpen ? menu.close() : menu.open(),
              child: SizedBox.square(
                dimension: size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.square(
                      dimension: size - 4,
                      child: CircularProgressIndicator(
                        // Waiting to start: a full, faint ring.
                        value: progress ?? 0,
                        strokeWidth: 2,
                        color: colors.brand,
                        backgroundColor: colors.brand.withValues(alpha: 0.25),
                      ),
                    ),
                    Icon(
                      LucideIcons.download,
                      size: AppIconSize.small,
                      color: colors.brand,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
