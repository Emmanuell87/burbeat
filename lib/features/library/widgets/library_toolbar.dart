// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';

/// One criterion of a [LibraryToolbar]'s sort menu. Picking it starts in
/// its natural direction ([ascendingByDefault]: names A→Z, dates and counts
/// highest first); picking it again flips the direction.
typedef SortOption<S> = ({S value, String label, bool ascendingByDefault});

/// Toolbar row above a library-like list (songs, playlists): the main action,
/// the item count, a filter that unfolds from its button (or Ctrl+F) and the
/// sort menu. Nothing in it looks like a search: that's the top bar's, which
/// finds the library's songs too.
///
/// The filter stays open while it holds text and folds back when it loses
/// focus empty; Esc or its ✕ clears and closes it. Below [compactWidth] the
/// action, the filter and the sort show only their icons.
class LibraryToolbar<S> extends StatefulWidget {
  const LibraryToolbar({
    super.key,
    required this.colors,
    required this.actionIcon,
    required this.actionLabel,
    required this.onAction,
    required this.count,
    required this.filterController,
    required this.filterFocusNode,
    required this.filterHint,
    required this.onFilterChanged,
    required this.sort,
    required this.ascending,
    required this.sortOptions,
    required this.onSort,
    this.shortcutEnabled,
  });

  static const double height = 40;
  static const double compactWidth = 480;

  final CustomColors colors;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback onAction;

  /// E.g. "128 songs".
  final String count;

  final TextEditingController filterController;
  final FocusNode filterFocusNode;
  final String filterHint;
  final ValueChanged<String> onFilterChanged;

  final S sort;
  final bool ascending;
  final List<SortOption<S>> sortOptions;

  /// A new criterion (in its natural direction) or a new direction.
  final void Function(S sort, bool ascending) onSort;

  /// Whether Ctrl+F may open the filter right now (e.g. not while the player
  /// covers the list). Null = always.
  final bool Function()? shortcutEnabled;

  @override
  State<LibraryToolbar<S>> createState() => _LibraryToolbarState<S>();
}

class _LibraryToolbarState<S> extends State<LibraryToolbar<S>> {
  bool _open = false;

  bool get _filterShown => _open || widget.filterController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.filterFocusNode.addListener(_onFocusChange);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(covariant LibraryToolbar<S> old) {
    super.didUpdateWidget(old);
    if (old.filterFocusNode != widget.filterFocusNode) {
      old.filterFocusNode.removeListener(_onFocusChange);
      widget.filterFocusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    widget.filterFocusNode.removeListener(_onFocusChange);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _onFocusChange() {
    final node = widget.filterFocusNode;
    if (!node.hasFocus && widget.filterController.text.isEmpty && _open) {
      setState(() => _open = false);
    }
  }

  void _openFilter() {
    setState(() => _open = true);
    // The field exists from the next frame on.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.filterFocusNode.requestFocus();
    });
  }

  void _closeFilter() {
    widget.filterController.clear();
    widget.onFilterChanged('');
    widget.filterFocusNode.unfocus();
    setState(() => _open = false);
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyF ||
        !HardwareKeyboard.instance.isControlPressed ||
        !(widget.shortcutEnabled?.call() ?? true)) {
      return false;
    }
    _openFilter();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < LibraryToolbar.compactWidth;
        return SizedBox(
          height: LibraryToolbar.height,
          child: Row(
            children: [
              _action(compact),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  child: _filterShown ? _field() : _count(),
                ),
              ),
              // The filter's button sits with the sort; the open field
              // replaces it (and the count).
              const SizedBox(width: 4),
              if (!_filterShown) _filterButton(compact),
              _sortButton(compact),
            ],
          ),
        );
      },
    );
  }

  Widget _action(bool compact) {
    final c = widget.colors;
    final style = FilledButton.styleFrom(
      backgroundColor: c.brand,
      foregroundColor: c.textPrimary,
      textStyle: const TextStyle(
        fontSize: AppTextSize.meta,
        fontWeight: FontWeight.w600,
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
      minimumSize: compact ? const Size.square(32) : const Size(0, 32),
      padding: compact
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 14),
    );
    if (compact) {
      return Tooltip(
        message: widget.actionLabel,
        child: FilledButton(
          style: style,
          onPressed: widget.onAction,
          child: Icon(widget.actionIcon, size: AppIconSize.small),
        ),
      );
    }
    return FilledButton.icon(
      style: style,
      onPressed: widget.onAction,
      icon: Icon(widget.actionIcon, size: AppIconSize.small),
      label: Text(widget.actionLabel),
    );
  }

  /// Looks like the sort beside it.
  Widget _filterButton(bool compact) {
    final color = widget.colors.textSecondary;
    if (compact) {
      return IconButton(
        icon: const Icon(LucideIcons.listFilter, size: AppIconSize.action),
        color: color,
        tooltip: tr.filterCtrlF,
        visualDensity: VisualDensity.compact,
        onPressed: _openFilter,
      );
    }
    return Tooltip(
      message: tr.filterCtrlF,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: color,
          iconColor: color,
          textStyle: const TextStyle(fontSize: AppTextSize.meta),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: _openFilter,
        icon: const Icon(LucideIcons.listFilter, size: AppIconSize.small),
        label: Text(tr.filterButton),
      ),
    );
  }

  Widget _count() => Text(
    widget.count,
    key: const ValueKey('count'),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: widget.colors.textSecondary,
      fontSize: AppTextSize.meta,
    ),
  );

  Widget _field() {
    final c = widget.colors;
    final radius = BorderRadius.circular(16);
    return Focus(
      key: const ValueKey('field'),
      // Esc clears and closes (the field itself ignores it).
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          _closeFilter();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SizedBox(
        height: 32,
        child: TextField(
          controller: widget.filterController,
          focusNode: widget.filterFocusNode,
          onChanged: (v) {
            widget.onFilterChanged(v);
            setState(() {});
          },
          style: TextStyle(color: c.textPrimary, fontSize: AppTextSize.meta),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: c.textPrimary.withValues(alpha: 0.07),
            hoverColor: c.textPrimary.withValues(alpha: 0.03),
            hintText: widget.filterHint,
            hintStyle: TextStyle(
              color: c.textSecondary,
              fontSize: AppTextSize.meta,
            ),
            prefixIcon: Icon(
              LucideIcons.listFilter,
              size: AppIconSize.small,
              color: c.textSecondary,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 34,
              minHeight: 32,
            ),
            suffixIcon: IconButton(
              icon: const Icon(LucideIcons.x, size: AppIconSize.tiny),
              color: c.textSecondary,
              tooltip: tr.closeFilter,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              onPressed: _closeFilter,
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 32,
              minHeight: 32,
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
            border: OutlineInputBorder(
              borderRadius: radius,
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: radius,
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: radius,
              borderSide: BorderSide(color: c.brand.withValues(alpha: 0.6)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sortButton(bool compact) {
    final c = widget.colors;
    final current = widget.sortOptions.firstWhere(
      (o) => o.value == widget.sort,
    );

    // Up = ascending (A→Z, oldest/fewest first); down = descending.
    final arrow = widget.ascending
        ? LucideIcons.arrowUp
        : LucideIcons.arrowDown;

    return PopupMenuButton<S>(
      tooltip: tr.sortedBy(current.label, ascending: widget.ascending),
      position: PopupMenuPosition.under,
      borderRadius: BorderRadius.circular(8),
      onSelected: (value) {
        if (value == widget.sort) {
          widget.onSort(value, !widget.ascending); // again: flip
        } else {
          final option = widget.sortOptions.firstWhere((o) => o.value == value);
          widget.onSort(value, option.ascendingByDefault);
        }
      },
      itemBuilder: (_) => [
        for (final o in widget.sortOptions)
          MenuTile(
            value: o.value,
            height: 36,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    o.label,
                    style: o.value == widget.sort
                        ? TextStyle(color: c.brand, fontWeight: FontWeight.w600)
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                // The current criterion shows its direction; same width on
                // every row, so labels stay aligned.
                SizedBox(
                  width: 16,
                  child: o.value == widget.sort
                      ? Tooltip(
                          message: widget.ascending
                              ? tr.ascendingFlip
                              : tr.descendingFlip,
                          child: Icon(
                            arrow,
                            size: AppIconSize.small,
                            color: c.brand,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact) ...[
              Text(
                current.label,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: AppTextSize.meta,
                ),
              ),
              const SizedBox(width: 4),
            ],
            // Narrow: the sort icon alone (a bare arrow wouldn't read as
            // sorting), pointing the current way.
            compact
                ? Icon(
                    widget.ascending
                        ? LucideIcons.arrowUpNarrowWide
                        : LucideIcons.arrowDownWideNarrow,
                    size: AppIconSize.action,
                    color: c.textSecondary,
                  )
                : Icon(arrow, size: AppIconSize.tiny, color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}
