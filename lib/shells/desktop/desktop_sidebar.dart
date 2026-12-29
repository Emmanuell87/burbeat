// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../app/navigation/app_navigator.dart';
import '../../core/l10n/language.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import 'panel_sizing.dart';

/// The desktop sidebar: collapse toggle, the sections (Home, Library,
/// Playlists, Settings) and the API status. Collapsed, only the icons show
/// (labels become tooltips).
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.width,
    required this.expanded,
    required this.currentRoute,
    required this.apiOnline,
    required this.onToggle,
    required this.onNavigate,
  });

  /// Width on screen (animated when it changes).
  final double width;

  /// Whether it shows expanded (the window may force it collapsed).
  final bool expanded;

  /// The section on screen, highlighted.
  final AppRoute currentRoute;

  /// Whether the API answered; null while checking.
  final bool? apiOnline;

  final VoidCallback onToggle;
  final void Function(AppRoute route) onNavigate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return AnimatedContainer(
      // Always animated: dragging the edge snaps between the two states.
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      width: width,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(PanelSizing.cardRadius),
      ),
      // Ink layer above the card color (hover/splash of the items).
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Collapse toggle — same height as top bar (48px)
            Tooltip(
              message: expanded ? '' : tr.expand,
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: onToggle,
                child: SizedBox(
                  height: 48,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Icon(
                          expanded
                              ? LucideIcons.chevronLeft
                              : LucideIcons.chevronRight,
                          color: colors.textPrimary,
                          size: AppIconSize.action,
                        ),
                        Flexible(
                          child: AnimatedOpacity(
                            opacity: expanded ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 150),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: Text(
                                tr.collapse,
                                overflow: TextOverflow.clip,
                                maxLines: 1,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: AppTextSize.rowTitle,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            // Nav items
            _navItem(LucideIcons300.house, tr.home, AppRoute.home, colors),
            _navItem(
              LucideIcons300.disc3,
              tr.library,
              AppRoute.library,
              colors,
            ),
            // square-* = playlist across the app (square-plus / square-minus).
            _navItem(
              LucideIcons300.squareLibrary,
              tr.playlists,
              AppRoute.playlists,
              colors,
            ),
            const Spacer(),
            _navItem(
              LucideIcons300.settings,
              tr.settings,
              AppRoute.settings,
              colors,
            ),
            // API status
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Tooltip(
                message: apiOnline == null
                    ? tr.checkingApi
                    : apiOnline!
                    ? tr.apiConnected
                    : tr.apiOffline,
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: apiOnline == null
                            ? Colors.grey
                            : apiOnline!
                            ? Colors.green
                            : Colors.red,
                      ),
                    ),
                    Flexible(
                      child: AnimatedOpacity(
                        opacity: expanded ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 150),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Text(
                            apiOnline == null
                                ? tr.checking
                                : apiOnline!
                                ? tr.connected
                                : tr.offline,
                            overflow: TextOverflow.clip,
                            maxLines: 1,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: AppTextSize.meta,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Active state only changes color (never a filled variant).
  Widget _navItem(
    IconData icon,
    String label,
    AppRoute route,
    CustomColors colors,
  ) {
    final active = currentRoute == route;
    // Collapsed: the label is hidden, so it shows as a tooltip instead
    // (an empty message shows none).
    return Tooltip(
      message: expanded ? '' : label,
      child: _navItemBody(icon, label, route, colors, active: active),
    );
  }

  Widget _navItemBody(
    IconData icon,
    String label,
    AppRoute route,
    CustomColors colors, {
    required bool active,
  }) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => onNavigate(route),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 44,
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? colors.brand.withValues(alpha: 0.15) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: active ? colors.brand : colors.textPrimary,
              size: AppIconSize.action,
            ),
            Flexible(
              child: AnimatedOpacity(
                opacity: expanded ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      color: active ? colors.brand : colors.textPrimary,
                      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                      fontSize: AppTextSize.rowTitle,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
