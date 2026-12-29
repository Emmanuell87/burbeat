// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/player/state/lyrics_model.dart';
import '../../../features/player/state/player_state.model.dart';
import '../../../features/player/widgets/lyrics_translate_button.dart';
import '../../../features/player/widgets/lyrics_view.dart';
import 'player_parts.dart';

class _LyricsRoute extends MaterialPageRoute<void> {
  _LyricsRoute({required this.animate, required super.builder});

  final bool animate;

  @override
  Duration get transitionDuration =>
      animate ? super.transitionDuration : Duration.zero;
}

/// The lyrics full screen, synced to the song: the current line bright,
/// the rest dimmed; tapping a line jumps there. It follows the song unless
/// the user scrolled a moment ago. Progress and previous / play / next at
/// the bottom.
class MobileLyricsPage extends StatelessWidget {
  const MobileLyricsPage({super.key, required this.background});

  /// The player's color (a bit lighter here).
  final Color background;

  /// Without [animate] it's there at once; closing it still animates.
  static Route<void> route(Color background, {bool animate = true}) =>
      _LyricsRoute(
        animate: animate,
        builder: (_) => MobileLyricsPage(background: background),
      );

  @override
  Widget build(BuildContext context) {
    final empty = context.select<LyricsModel, bool>((l) => l.lines.isEmpty);
    final title = context.select<PlayerStateModel, String>(
      (p) => p.title ?? '',
    );
    final author = context.select<PlayerStateModel, String>(
      (p) => p.author ?? '',
    );
    final bg = Color.lerp(background, Colors.white, 0.06)!;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: tr.backToPlayer,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      LucideIcons.chevronDown,
                      size: AppIconSize.touch,
                      color: Colors.white,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AppTextSize.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: playerTextDim,
                            fontSize: AppTextSize.meta,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Keeps its room without lyrics: the title stays centered.
                  const SizedBox(
                    width: 48,
                    child: LyricsTranslateButton(
                      color: Colors.white,
                      activeColor: playerAccent,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: empty
                  ? Center(
                      child: Text(
                        tr.noLyrics,
                        style: TextStyle(color: playerTextDim),
                      ),
                    )
                  : const LyricsView(
                      fg: Colors.white,
                      accent: Colors.white,
                      sizes: (
                        active: AppTextSize.lyricsLineActive,
                        inactive: AppTextSize.lyricsLine,
                      ),
                      phone: true,
                      padding: EdgeInsets.fromLTRB(24, 36, 24, 120),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  PlayerProgress(),
                  SizedBox(height: 4),
                  PlayerTransport(withModes: false, playSize: 60),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
