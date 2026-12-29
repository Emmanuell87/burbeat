// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import 'package:burbeat/features/streaming/stream_actions.dart';

import 'queue_item_tile.widget.dart';

import '../../../core/l10n/language.dart';

/// The highlighted "Now Playing" row at the top of the queue panel.
///
/// Extracted verbatim from the old monolithic `queue_view.widget.dart`. Shows
/// the current song with a hover-revealed "···" menu (Add to Up Next).
class NowPlayingTile extends StatefulWidget {
  const NowPlayingTile({
    super.key,
    required this.song,
    this.onPlayNext,
    this.inset = true,
  });

  final Song song;
  final VoidCallback? onPlayNext;

  /// See [QueueItemTile.inset].
  final bool inset;

  @override
  State<NowPlayingTile> createState() => _NowPlayingTileState();
}

class _NowPlayingTileState extends State<NowPlayingTile> {
  bool _isHovered = false;
  final GlobalKey _menuKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: widget.inset ? QueueItemTile.rowInset : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: _isHovered
              ? color.withValues(alpha: 0.12)
              : color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        // ListTile paints on the nearest Material; without this one the tint
        // above would hide it (and Flutter reports it on every build).
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
            leading: _thumb(widget.song.thumbnailUrl),
            title: Text(
              widget.song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: AppTextSize.rowTitle,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              widget.song.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: AppTextSize.rowSubtitle,
                color: theme.textTheme.bodyMedium?.color?.withValues(
                  alpha: 0.75,
                ),
              ),
            ),
            trailing: widget.onPlayNext != null
                ? AnimatedOpacity(
                    opacity: _isHovered ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 120),
                    child: IgnorePointer(
                      ignoring: !_isHovered,
                      child: IconButton(
                        key: _menuKey,
                        icon: const Icon(
                          LucideIcons300.ellipsis,
                          size: AppIconSize.action,
                        ),
                        tooltip: tr.moreOptions,
                        visualDensity: VisualDensity.compact,
                        onPressed: _showContextMenu,
                      ),
                    ),
                  )
                : const SizedBox(width: 40),
          ),
        ),
      ),
    );
  }

  Future<void> _showContextMenu() async {
    final renderBox = _menuKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      renderBox.localToGlobal(Offset.zero, ancestor: overlay) & renderBox.size,
      Offset.zero & overlay.size,
    );

    final keep = canAddToLibrary(context, widget.song);
    final download = canDownloadStreamed(context, widget.song);
    final action = await showMenu<_NowPlayingAction>(
      context: context,
      position: position,
      items: [
        MenuTile(
          value: _NowPlayingAction.addToUpNext,
          child: _MenuRow(icon: LucideIcons.listEnd, label: tr.addToUpNext),
        ),
        if (keep)
          MenuTile(
            value: _NowPlayingAction.library,
            child: _MenuRow(
              icon: LucideIcons.heartPlus,
              label: tr.addToLibrary,
            ),
          ),
        if (download)
          MenuTile(
            value: _NowPlayingAction.download,
            child: _MenuRow(icon: LucideIcons.download, label: tr.download),
          ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case _NowPlayingAction.addToUpNext:
        widget.onPlayNext?.call();
      case _NowPlayingAction.library:
        addToLibrary(context, widget.song);
      case _NowPlayingAction.download:
        downloadStreamedSong(context, widget.song);
      case null:
        break;
    }
  }

  Widget _thumb(String? urlOrPath) {
    const size = 44.0;
    final radius = BorderRadius.circular(6);
    if (urlOrPath == null || urlOrPath.isEmpty) {
      return _placeholder(radius, size);
    }
    if (urlOrPath.startsWith('http')) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(
          urlOrPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _placeholder(radius, size),
        ),
      );
    }
    return ClipRRect(
      borderRadius: radius,
      child: Image.file(
        File(urlOrPath),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(radius, size),
      ),
    );
  }

  Widget _placeholder(BorderRadius radius, double size) => ClipRRect(
    borderRadius: radius,
    child: Container(
      width: size,
      height: size,
      color: Colors.grey.withValues(alpha: 0.25),
      child: const Icon(LucideIcons.eighthNotes, size: AppIconSize.artQueue),
    ),
  );
}

enum _NowPlayingAction { addToUpNext, library, download }

/// A menu entry: icon and label.
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: AppIconSize.action),
      const SizedBox(width: 12),
      Text(label),
    ],
  );
}
