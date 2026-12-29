// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/l10n/language.dart';
import '../../core/platform/app_window.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../../core/ui/character.dart';
import '../../core/ui/window_strip.dart';
import '../../features/downloads/widgets/desktop_downloads_button.dart';
import 'top_bar_layout.dart';

/// The desktop top bar: logo, title (when it fits), back/forward arrows,
/// the search field centered on the window, the downloads (while there
/// are) and the import button. It's the window's title bar too: moved from
/// its empty parts, with room for the window's buttons at the right end
/// (they are drawn over everything, see [WindowButtonsOver]).
class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({
    super.key,
    required this.onBack,
    required this.onForward,
    required this.search,
    required this.onImport,
  });

  /// Back/forward in the history; null when there's nowhere to go.
  final VoidCallback? onBack;
  final VoidCallback? onForward;

  /// The search field.
  final Widget search;

  /// Import a local audio file.
  final VoidCallback onImport;

  /// Height of the app top bar (the sidebar's collapse row matches it).
  static const double height = AppWindow.stripHeight;

  // Top bar leading block: logo, title (when it fits) and the history
  // arrows. The widths add up to what the block takes, so the title can be
  // left out before it squeezes the search.
  static const double _logoSize = AppIconSize.logo;
  static const double _titleGap = 10;
  static const double _arrowsGap = 12;
  static const double _navArrowSize = 32;
  static const double _navArrowSpacing = 4;
  static const double _leadingPadding = 16;
  static const double _leadingWithoutTitle =
      2 * _leadingPadding +
      _logoSize +
      _arrowsGap +
      2 * _navArrowSize +
      _navArrowSpacing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final titleStyle = TextStyle(
      color: colors.textPrimary,
      fontWeight: FontWeight.w700,
      fontSize: AppTextSize.subtitle,
    );
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          const Positioned.fill(child: WindowDragArea()),
          Positioned.fill(
            child: ValueListenableBuilder<bool>(
              valueListenable: AppWindow.instance.hasStrip,
              builder: (_, strip, _) =>
                  _contents(colors, titleStyle, windowButtons: strip),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contents(
    CustomColors colors,
    TextStyle titleStyle, {
    required bool windowButtons,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final title = TextPainter(
        text: TextSpan(text: 'Burbeat', style: titleStyle),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final showTitle = TopBarLayoutDelegate.leadingFits(
        constraints.maxWidth,
        _leadingWithoutTitle + _titleGap + title.width,
      );
      title.dispose();
      // Search centered on the window, sized by its width (see
      // TopBarLayoutDelegate).
      return CustomMultiChildLayout(
        delegate: TopBarLayoutDelegate(),
        children: [
          LayoutId(
            id: TopBarSlot.leading,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _leadingPadding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The window is moved from them too.
                  const IgnorePointer(
                    child: SizedBox.square(
                      dimension: _logoSize,
                      child: Center(child: AppLogo(size: _logoSize)),
                    ),
                  ),
                  if (showTitle) ...[
                    const SizedBox(width: _titleGap),
                    IgnorePointer(child: Text('Burbeat', style: titleStyle)),
                  ],
                  const SizedBox(width: _arrowsGap),
                  _navArrow(LucideIcons.chevronLeft, tr.goBack, onBack, colors),
                  const SizedBox(width: _navArrowSpacing),
                  _navArrow(
                    LucideIcons.chevronRight,
                    tr.goForward,
                    onForward,
                    colors,
                  ),
                ],
              ),
            ),
          ),
          LayoutId(id: TopBarSlot.search, child: search),
          LayoutId(
            id: TopBarSlot.trailing,
            child: Padding(
              padding: EdgeInsets.only(
                right: windowButtons ? WindowButtons.width + 4 : 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const DesktopDownloadsButton(),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: Icon(
                      LucideIcons.folderOpen,
                      size: AppIconSize.topBar,
                      color: colors.textSecondary,
                    ),
                    tooltip: tr.importLocalFile,
                    onPressed: onImport,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  /// Round back/forward button of the top bar; dimmed when there's nowhere
  /// to go ([onTap] null).
  Widget _navArrow(
    IconData icon,
    String tooltip,
    VoidCallback? onTap,
    CustomColors colors,
  ) {
    final enabled = onTap != null;
    return Tooltip(
      message: enabled ? tooltip : '',
      child: Material(
        color: colors.panel,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: SizedBox.square(
            dimension: _navArrowSize,
            child: Icon(
              icon,
              size: AppIconSize.action,
              color: enabled
                  ? colors.textPrimary
                  : colors.textSecondary.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}
