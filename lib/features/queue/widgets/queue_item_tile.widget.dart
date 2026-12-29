// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
// The package's immediate drag-start listener is the counterpart of Flutter's
// ReorderableDragStartListener for its own list, but it isn't exported.
// Flutter's listener only talks to SliverReorderableList, so it can't be used
// here. Package version is pinned in pubspec.yaml because of this import.
// ignore: implementation_imports
import 'package:animated_reorderable_list/src/component/drag_listener.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:burbeat/core/ui/options_sheet.dart';
import 'package:burbeat/features/library/widgets/song_options.dart';
import 'package:burbeat/features/streaming/stream_actions.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import '../../../core/l10n/language.dart';

/// Reusable queue row tile.
///
/// Desktop (mouse):
/// - Hover: background highlight + play overlay on artwork thumbnail.
/// - Click anywhere on the row: triggers [onTap].
/// - Drag to reorder (when [reorderIndex] is provided, no visible handle):
///   click-and-drag anywhere on the row but the `···`, immediately.
/// - Trailing `···` button: visible only on hover; opens a custom icon menu.
///
/// Touch (phone):
/// - Tap anywhere on the row: triggers [onTap] (no press highlight).
/// - Long-press: the song's menu sheet (Up Next, playlist, remove).
/// - Drag the trailing ≡ zone to reorder; the row lights up while dragged
///   (see [queueDragProxy]).
/// - Swipe the row left: [onSwipedAway].
class QueueItemTile extends StatefulWidget {
  const QueueItemTile({
    super.key,
    required this.song,
    required this.isCurrent,
    this.reorderIndex,
    this.onTap,
    this.onRemove,
    this.onPlayNext,
    this.onSwipedAway,
    this.showUpNextBadge = false,
    this.inset = true,
    this.compact = false,
  });

  /// Space between a queue row and the panel's edges. Rows are rounded, so
  /// they don't touch the edges.
  static const rowInset = EdgeInsets.symmetric(horizontal: 8);

  final Song song;
  final bool isCurrent;

  /// Index of this row in its reorderable list. On desktop, enables immediate
  /// drag from anywhere on the row but the `···`.
  final int? reorderIndex;

  /// Play this song (click on artwork). Context-dependent callback.
  final VoidCallback? onTap;

  /// Remove from list. Label derived from [showUpNextBadge].
  final VoidCallback? onRemove;

  /// "Add to Up Next" — only shown when [showUpNextBadge] is false.
  final VoidCallback? onPlayNext;

  /// Touch only: the row was swiped away to the left. The caller removes it
  /// (and keeps its leaving copy hidden: it's already off screen).
  final VoidCallback? onSwipedAway;

  /// When true: shows "UP NEXT" badge + remove label reads "Remove from Up Next".
  final bool showUpNextBadge;

  /// Whether the row keeps [rowInset] around itself. False when the caller
  /// places it (the flying copy during a song change).
  final bool inset;

  /// One line ("title · artist") with small artwork, touch only (see
  /// [QueueCompact]). Given by the list, not read from the context: a
  /// dragged row is drawn in the overlay, outside it.
  final bool compact;

  @override
  State<QueueItemTile> createState() => _QueueItemTileState();
}

class _QueueItemTileState extends State<QueueItemTile> {
  bool _isHovered = false;
  final GlobalKey _menuButtonKey = GlobalKey();

  Color _tileColor(ThemeData theme) {
    if (widget.isCurrent && _isHovered) {
      return theme.colorScheme.primary.withValues(alpha: 0.12);
    }
    if (widget.isCurrent) {
      return theme.colorScheme.primary.withValues(alpha: 0.06);
    }
    if (_isHovered) {
      return theme.colorScheme.onSurface.withValues(alpha: 0.06);
    }
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = widget.isCurrent
        ? theme.colorScheme.primary
        : theme.textTheme.bodyLarge?.color;

    final touch = !_isDesktop(theme.platform);
    final compact = widget.compact && touch;

    // Text column — this is the draggable area.
    Widget textColumn = compact
        ? _compactText(theme, color: textColor)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: AppTextSize.rowTitle,
                  color: textColor,
                  fontWeight: widget.isCurrent
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              _buildSubtitle(theme),
            ],
          );

    final padding = EdgeInsets.symmetric(
      horizontal: 8,
      vertical: compact ? 4 : 6,
    );
    final radius = BorderRadius.circular(8);

    // Desktop: a click anywhere on the row plays it (the `···` keeps its
    // own); click-and-drag anywhere but the `···` reorders, right away.
    // Touch has the trailing handle (and the list's long-press) instead.
    Widget desktopRow() {
      Widget main = Row(
        children: [
          _ArtworkWithOverlay(
            urlOrPath: widget.song.thumbnailUrl,
            isHovered: _isHovered,
          ),
          const SizedBox(width: 12),
          Expanded(child: textColumn),
        ],
      );
      if (widget.reorderIndex != null) {
        main = ReorderableGridDragStartListener(
          index: widget.reorderIndex!,
          // Painted, so the empty space after a short title catches the
          // press too.
          child: ColoredBox(color: Colors.transparent, child: main),
        );
      }
      return Row(
        children: [
          Expanded(child: main),
          _buildTrailingButton(context),
        ],
      );
    }

    // Touch: the row plays on tap, except its right end, which is all drag
    // handle (full height), so a reorder is easy to start.
    Widget touchRow() => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              borderRadius: radius,
              onTap: widget.onTap,
              onLongPress: _openSheet,
              // Pressing doesn't light the row: a tap plays it (and flies
              // it up), a long press opens its menu.
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              child: Padding(
                padding: padding.copyWith(right: 0),
                child: Row(
                  children: [
                    _ArtworkThumb(
                      urlOrPath: widget.song.thumbnailUrl,
                      size: compact ? 40 : 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: textColumn),
                  ],
                ),
              ),
            ),
          ),
          _buildDragHandle(theme, compact: compact),
        ],
      ),
    );
    // Rounded, 8px inside the panel; the content lines up with the headers.
    final margin = widget.inset ? QueueItemTile.rowInset : EdgeInsets.zero;
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      // On touch the margin goes outside the swipe, so its red stays inside.
      margin: touch ? EdgeInsets.zero : margin,
      decoration: BoxDecoration(color: _tileColor(theme), borderRadius: radius),
      child: touch
          // Its own Material: while dragged, the row is drawn in the
          // overlay, away from the sheet's.
          ? Material(type: MaterialType.transparency, child: touchRow())
          : MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: Padding(padding: padding, child: desktopRow()),
              ),
            ),
    );
    if (!touch) return tile;
    if (widget.onSwipedAway == null)
      return Padding(padding: margin, child: tile);

    return Padding(
      padding: margin,
      child: Dismissible(
        key: ObjectKey(widget.song),
        direction: DismissDirection.endToStart,
        // No collapse of its own: the list closes the gap.
        resizeDuration: null,
        onDismissed: (_) => widget.onSwipedAway!(),
        background: _SwipeBackground(radius: radius),
        child: tile,
      ),
    );
  }

  /// Touch: the song's menu sheet, with what this row allows.
  void _openSheet() {
    final song = widget.song;
    showSongSheet(context, song, [
      if (widget.onPlayNext != null)
        SheetOption(
          icon: LucideIcons.listStart,
          label: tr.addToUpNext,
          onTap: widget.onPlayNext!,
        ),
      ...addToLibraryOptions(context, song),
      if (canDownloadStreamed(context, song))
        SheetOption(
          icon: LucideIcons.download,
          label: tr.download,
          onTap: () => downloadStreamedSong(context, song),
        ),
      addToPlaylistOption(context, song),
      if (widget.onRemove != null)
        SheetOption(
          icon: LucideIcons.listX,
          label: widget.showUpNextBadge
              ? tr.removeFromUpNext
              : tr.removeFromQueue,
          danger: true,
          onTap: widget.onRemove!,
        ),
    ]);
  }

  /// Width of the touch drag zone at the row's right end.
  static const double _handleWidth = 72;
  static const double _compactHandleWidth = 52;

  /// Compact: title and artist on two small lines (one line squeezed the
  /// artist out; two keep both readable in little height).
  Widget _compactText(ThemeData theme, {required Color? color}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontSize: AppTextSize.body,
            height: 1.2,
            color: color,
            fontWeight: widget.isCurrent ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        Text(
          widget.song.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: AppTextSize.meta,
            height: 1.2,
            color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  /// Touch: the row's right end, all of it a ≡ handle that drags the row
  /// right away.
  Widget _buildDragHandle(ThemeData theme, {bool compact = false}) {
    if (widget.reorderIndex == null) return const SizedBox(width: 8);
    return ReorderableGridDragStartListener(
      index: widget.reorderIndex!,
      // Transparent, not empty: the whole zone takes the touch.
      child: ColoredBox(
        color: Colors.transparent,
        child: SizedBox(
          width: compact ? _compactHandleWidth : _handleWidth,
          child: Center(
            child: Icon(
              LucideIcons.equal,
              size: compact ? AppIconSize.action : AppIconSize.large,
              color: theme.textTheme.bodyMedium?.color?.withValues(
                alpha: compact ? 0.5 : 0.6,
              ),
              semanticLabel: tr.dragToReorder,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubtitle(ThemeData theme) {
    final authorText = Text(
      widget.song.author,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: AppTextSize.rowSubtitle,
        color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.75),
      ),
    );

    if (!widget.showUpNextBadge) return authorText;

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            tr.upNextBadge,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ),
        Expanded(child: authorText),
      ],
    );
  }

  Widget _buildTrailingButton(BuildContext context) {
    final hasOptions = widget.onPlayNext != null || widget.onRemove != null;

    if (!hasOptions) return const SizedBox(width: 40);

    return AnimatedOpacity(
      opacity: _isHovered ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 120),
      child: IgnorePointer(
        ignoring: !_isHovered,
        child: IconButton(
          key: _menuButtonKey,
          icon: const Icon(LucideIcons300.ellipsis, size: AppIconSize.action),
          tooltip: tr.moreOptions,
          visualDensity: VisualDensity.compact,
          onPressed: () => _showContextMenu(context),
        ),
      ),
    );
  }

  Future<void> _showContextMenu(BuildContext context) async {
    final renderBox =
        _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;

    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      renderBox.localToGlobal(Offset.zero, ancestor: overlay) & renderBox.size,
      Offset.zero & overlay.size,
    );

    final keep = canAddToLibrary(context, widget.song);
    final download = canDownloadStreamed(context, widget.song);
    final action = await showMenu<_MenuAction>(
      context: context,
      position: position,
      items: [
        if (widget.onPlayNext != null)
          MenuTile<_MenuAction>(
            value: _MenuAction.addToUpNext,
            child: _MenuRow(icon: LucideIcons.listEnd, label: tr.addToUpNext),
          ),
        if (keep)
          MenuTile<_MenuAction>(
            value: _MenuAction.library,
            child: _MenuRow(
              icon: LucideIcons.heartPlus,
              label: tr.addToLibrary,
            ),
          ),
        if (download)
          MenuTile<_MenuAction>(
            value: _MenuAction.download,
            child: _MenuRow(icon: LucideIcons.download, label: tr.download),
          ),
        if (widget.onRemove != null)
          MenuTile<_MenuAction>(
            value: _MenuAction.remove,
            child: _MenuRow(
              icon: LucideIcons.listX,
              label: widget.showUpNextBadge
                  ? tr.removeFromUpNext
                  : tr.removeFromQueue,
            ),
          ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case _MenuAction.addToUpNext:
        widget.onPlayNext?.call();
      case _MenuAction.library:
        addToLibrary(context, widget.song);
      case _MenuAction.download:
        downloadStreamedSong(context, widget.song);
      case _MenuAction.remove:
        widget.onRemove?.call();
      case null:
        break;
    }
  }
}

enum _MenuAction { addToUpNext, library, download, remove }

/// The row being dragged to reorder: all of it lit and lifted, opaque so
/// the rows it passes over don't show through. For the lists'
/// `proxyDecorator`.
/// It's lit over [background], what the list sits on (the panel's color
/// if not given).
Widget queueDragProxy(
  Widget child,
  int index,
  Animation<double> animation, {
  Color? background,
}) {
  return Builder(
    builder: (context) {
      final theme = Theme.of(context);
      final base =
          background ??
          theme.extension<CustomColors>()?.panel ??
          theme.colorScheme.surface;
      final lit = Color.alphaBlend(
        theme.colorScheme.onSurface.withValues(alpha: 0.10),
        base,
      );
      return Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: QueueItemTile.rowInset,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: lit,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x59000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      );
    },
  );
}

bool _isDesktop(TargetPlatform platform) => switch (platform) {
  TargetPlatform.windows ||
  TargetPlatform.linux ||
  TargetPlatform.macOS => true,
  _ => false,
};

// ─── Swipe-to-remove background ──────────────────────────────────────────────

/// What shows behind a row swiped left: red, with a remove icon at the end.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.radius});

  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final red =
        theme.extension<CustomColors>()?.danger ?? theme.colorScheme.error;
    return DecoratedBox(
      decoration: BoxDecoration(color: red, borderRadius: radius),
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: EdgeInsets.only(right: 20),
          child: Icon(
            LucideIcons.listX,
            color: Colors.white,
            size: AppIconSize.action,
            semanticLabel: tr.remove,
          ),
        ),
      ),
    );
  }
}

// ─── Menu row (icon + label) ──────────────────────────────────────────────────

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.action),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }
}

// ─── Artwork with hover play overlay ─────────────────────────────────────────

class _ArtworkWithOverlay extends StatelessWidget {
  const _ArtworkWithOverlay({required this.urlOrPath, required this.isHovered});

  final String? urlOrPath;
  final bool isHovered;

  @override
  Widget build(BuildContext context) {
    // The play overlay is only a hint: the whole row takes the click.
    return IgnorePointer(
      child: Stack(
        children: [
          _ArtworkThumb(urlOrPath: urlOrPath),
          if (isHovered)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 44,
                height: 44,
                color: Colors.black.withValues(alpha: 0.45),
                child: const Center(
                  child: Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: AppIconSize.artQueue,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Artwork thumbnail ────────────────────────────────────────────────────────

class _ArtworkThumb extends StatelessWidget {
  const _ArtworkThumb({required this.urlOrPath, this.size = 44});

  final String? urlOrPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(6);

    if (urlOrPath == null || urlOrPath!.isEmpty) return _placeholder(radius);

    final val = urlOrPath!;
    if (val.startsWith('http://') || val.startsWith('https://')) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(
          val,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _placeholder(radius),
        ),
      );
    }

    final file = File(val);
    if (!file.existsSync()) return _placeholder(radius);

    return ClipRRect(
      borderRadius: radius,
      child: Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(radius),
      ),
    );
  }

  Widget _placeholder(BorderRadius radius) => ClipRRect(
    borderRadius: radius,
    child: Container(
      width: size,
      height: size,
      color: Colors.grey.withValues(alpha: 0.25),
      child: const Icon(LucideIcons.eighthNotes, size: AppIconSize.artQueue),
    ),
  );
}
