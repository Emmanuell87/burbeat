// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/icon_sizes.dart';
import '../state/lyrics_model.dart';

/// Shows or hides the translation under each line of the lyrics. It stays
/// on for the next songs. Nothing where there are no lyrics.
class LyricsTranslateButton extends StatelessWidget {
  const LyricsTranslateButton({
    super.key,
    required this.color,
    required this.activeColor,
    this.size = AppIconSize.large,
  });

  final Color color;

  /// While the translation is on.
  final Color activeColor;
  final double size;

  Future<void> _toggle(BuildContext context, LyricsModel lyrics) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final result = await lyrics.setTranslating(!lyrics.translating);
    // Said only when asked for by hand, not on every song.
    final message = switch (result) {
      TranslationStatus.sameLanguage => tr.lyricsAlreadySpanish,
      TranslationStatus.failed => tr.couldntTranslate,
      _ => null,
    };
    if (message != null) {
      messenger?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsModel?>();
    if (lyrics == null || lyrics.lines.isEmpty) return const SizedBox.shrink();
    final on = lyrics.translating;
    return IconButton(
      tooltip: on ? tr.hideTranslation : tr.translate,
      onPressed: () => _toggle(context, lyrics),
      icon: lyrics.translationStatus == TranslationStatus.loading
          ? SizedBox.square(
              dimension: size,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: CircularProgressIndicator(
                  color: activeColor,
                  strokeWidth: 2,
                ),
              ),
            )
          : Icon(
              LucideIcons.languages,
              size: size,
              color: on ? activeColor : color,
            ),
    );
  }
}
