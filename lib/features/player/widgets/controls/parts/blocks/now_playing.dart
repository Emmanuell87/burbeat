// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../../player_controls.widget.dart';

/// Left-side block: album art + title + artist.
class _NowPlayingBlock extends StatelessWidget {
  const _NowPlayingBlock();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<PlayerStateModel>();
    final colors = Theme.of(context).extension<CustomColors>()!;

    if (state.id == null) return const SizedBox.shrink();

    // Width is limited by the bar layout (PlayerBarLayoutDelegate.leftMaxWidth).
    return _content(state, colors);
  }

  Widget _content(PlayerStateModel state, CustomColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: state.backgroundUrl != null
                ? Image.file(
                    File(state.backgroundUrl!),
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    cacheWidth: 104,
                  )
                : Container(
                    width: 52,
                    height: 52,
                    color: colors.textSecondary.withValues(alpha: 0.1),
                    child: Icon(
                      LucideIcons.eighthNotes,
                      size: AppIconSize.artBar,
                      color: colors.textSecondary,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          // Title + artist
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Long titles scroll after a pause instead of being cut.
                MarqueeText(
                  state.title ?? '',
                  style: TextStyle(
                    fontSize: AppTextSize.compactTitle,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                MarqueeText(
                  state.author ?? '',
                  style: TextStyle(
                    fontSize: AppTextSize.tiny,
                    color: colors.textSecondary,
                  ),
                ),
                // Controlling another device: where it plays.
                const PlayingOnLabel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
