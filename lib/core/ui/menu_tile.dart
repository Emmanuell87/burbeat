// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/theme/text_styles.dart';
import 'package:flutter/material.dart';

/// A popup menu item styled like the app's list rows: the hover/press
/// highlight is a rounded tile inset from the menu's edges, instead of
/// Material's full-width rectangle.
///
/// Drop-in for [PopupMenuItem] (same value/tap/enabled behavior). The text
/// matches a song row's title; rows are 40px, not Material's 48.
class MenuTile<T> extends PopupMenuItem<T> {
  const MenuTile({
    super.key,
    super.value,
    super.onTap,
    super.enabled,
    super.height = 40,
    required super.child,
  });

  /// Gap between the tile and the menu's edges.
  static const double inset = 6;

  @override
  PopupMenuItemState<T, MenuTile<T>> createState() => _MenuTileState<T>();
}

class _MenuTileState<T> extends PopupMenuItemState<T, MenuTile<T>> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final states = <WidgetState>{if (!widget.enabled) WidgetState.disabled};
    final base = theme.textTheme.labelLarge!.copyWith(
      fontSize: AppTextSize.rowTitle,
      fontWeight: FontWeight.w400,
    );
    final style =
        PopupMenuTheme.of(context).labelTextStyle?.resolve(states) ??
        base.apply(
          color: widget.enabled
              ? theme.colorScheme.onSurface
              : theme.colorScheme.onSurface.withValues(alpha: 0.38),
        );

    Widget content = DefaultTextStyle(
      style: style,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: buildChild(),
          ),
        ),
      ),
    );
    if (!widget.enabled) {
      content = IconTheme.merge(
        data: const IconThemeData(opacity: 0.5),
        child: content,
      );
    }

    return MergeSemantics(
      child: buildSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MenuTile.inset),
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: widget.enabled ? handleTap : null,
            canRequestFocus: widget.enabled,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: ListTileTheme.merge(
              contentPadding: EdgeInsets.zero,
              // Its own says nothing can be clicked: the menu's row can.
              mouseCursor: const WidgetStatePropertyAll(MouseCursor.defer),
              titleTextStyle: style,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
