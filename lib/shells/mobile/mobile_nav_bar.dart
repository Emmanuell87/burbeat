// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/l10n/language.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';

/// The phone layout's sections, one per bottom tab.
enum MobileTab { home, search, library }

/// The left side of the phone in landscape, like Spotify's: the sections
/// with their names on top and the mini player ([bottom]) under them, so the
/// lists beside it get the whole height.
class MobileSidePanel extends StatelessWidget {
  const MobileSidePanel({
    super.key,
    required this.current,
    required this.onTap,
    this.searchBadge = 0,
    this.bottom,
  });

  /// Its width, without the camera cutout when that's on the left.
  static const double width = 190;

  final MobileTab current;
  final ValueChanged<MobileTab> onTap;

  /// Songs downloading or queued, shown on Search (none: 0).
  final int searchBadge;
  final Widget? bottom;

  static const _activeIcon = Color(0xFFCE93D8);
  static const _inactive = Color(0xFFA8A3AD);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: colors.panel,
      child: SizedBox(
        width: width + safe.left,
        child: Padding(
          padding: EdgeInsets.only(
            left: safe.left,
            top: safe.top,
            bottom: safe.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Scrolls when there's no room for all (the keyboard is up).
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _item(MobileTab.home, LucideIcons.house, tr.home),
                      _item(
                        MobileTab.search,
                        LucideIcons.search,
                        tr.search,
                        badge: searchBadge,
                        badgeColor: colors.brand,
                      ),
                      _item(MobileTab.library, LucideIcons.disc3, tr.library),
                    ],
                  ),
                ),
              ),
              if (bottom != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: bottom,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(
    MobileTab tab,
    IconData icon,
    String label, {
    int badge = 0,
    Color? badgeColor,
  }) {
    final active = tab == current;
    return Semantics(
      selected: active,
      button: true,
      label: badge > 0 ? tr.downloadingBadge(label, badge) : label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => onTap(tab),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Badge(
                  isLabelVisible: badge > 0,
                  label: Text('$badge'),
                  backgroundColor: badgeColor,
                  textColor: Colors.white,
                  child: Icon(
                    icon,
                    size: AppIconSize.touch,
                    color: active ? _activeIcon : _inactive,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTextSize.rowTitle,
                      fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                      color: active ? Colors.white : _inactive,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom tabs: Home, Search, Library. The active one shows its icon in the
/// brand's light purple and a white label; the others are grey.
class MobileNavBar extends StatelessWidget {
  const MobileNavBar({
    super.key,
    required this.current,
    required this.onTap,
    this.searchBadge = 0,
  });

  /// Height of the tabs, without the system's gesture area below them.
  static const double height = 64;

  final MobileTab current;
  final ValueChanged<MobileTab> onTap;

  /// Songs downloading or queued, shown on the Search tab (none: 0).
  final int searchBadge;

  static const _activeIcon = Color(0xFFCE93D8);
  static const _inactive = Color(0xFFA8A3AD);
  static const _border = Color(0xFF1F1C24);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        border: const Border(top: BorderSide(color: _border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              _tab(MobileTab.home, LucideIcons.house, tr.home),
              _tab(
                MobileTab.search,
                LucideIcons.search,
                tr.search,
                badge: searchBadge,
                badgeColor: colors.brand,
              ),
              _tab(MobileTab.library, LucideIcons.disc3, tr.library),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    MobileTab tab,
    IconData icon,
    String label, {
    int badge = 0,
    Color? badgeColor,
  }) {
    final active = tab == current;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        label: badge > 0 ? tr.downloadingBadge(label, badge) : label,
        excludeSemantics: true,
        child: InkResponse(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => onTap(tab),
          radius: 36,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                isLabelVisible: badge > 0,
                label: Text('$badge'),
                backgroundColor: badgeColor,
                textColor: Colors.white,
                child: Icon(
                  icon,
                  size: AppIconSize.touch,
                  color: active ? _activeIcon : _inactive,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppTextSize.tiny,
                  fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  color: active ? Colors.white : _inactive,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
