// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of 'mobile_player_page.dart';

// The player's lyrics: the line under the artwork and the card under the controls.

/// The lyrics line being sung, over the titles (a fixed slot, so the
/// layout doesn't jump; empty without synced lyrics). Tapping it opens the
/// lyrics (full screen in portrait, on the left panel in landscape).
class _LyricLine extends StatelessWidget {
  const _LyricLine({required this.background, this.height = 46});

  final Color background;

  /// The slot's height; the line travels all of it when it changes.
  final double height;

  /// The slot in landscape, where height is short.
  static const double compactHeight = 32;

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsModel>();
    final found =
        lyrics.status == LyricsStatus.found && lyrics.lines.isNotEmpty;
    String text = '';
    var dim = false;
    final index = lyrics.currentIndex;
    if (found) {
      if (lyrics.currentIndex < 0) {
        text = lyrics.lines.first.text; // before the singing starts
        dim = true;
      } else {
        text = lyrics.lines[lyrics.currentIndex].text;
        if (text.trim().isEmpty) text = '♪'; // a pause
      }
    }
    final line = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: LyricsText.style.copyWith(
        color: dim ? playerTextDim : Colors.white,
        fontSize: AppTextSize.lyricInline,
      ),
    );
    return SizedBox(
      height: height,
      child: !found
          ? null
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _Panes.read(context).open(_Pane.lyrics),
              // Like the full lyrics: the line moves up and out as the next
              // one comes up from below. Each line fills the whole slot, so
              // it travels its full height (not just the text's).
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                ),
                transitionBuilder: (child, animation) {
                  final incoming = child.key == ValueKey(index);
                  return SlideTransition(
                    position: Tween(
                      begin: Offset(0, incoming ? 1 : -1),
                      end: Offset.zero,
                    ).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  );
                },
                child: Align(
                  // By line, so a repeated line still moves on.
                  key: ValueKey(index),
                  alignment: Alignment.centerLeft,
                  child: line,
                ),
              ),
            ),
    );
  }
}

/// A preview of the lyrics under the player: the first [_pageLines] lines,
/// fixed. The line being sung is highlighted while it's one of them; past
/// them, all stay dim (the line under the artwork and the full lyrics
/// follow the song). Tapping it opens them full screen.
class _LyricsCard extends StatelessWidget {
  const _LyricsCard({required this.background});

  final Color background;

  static const _pageLines = 4;

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsModel>();
    final card = _cardColor(background);
    final found =
        lyrics.status == LyricsStatus.found && lyrics.lines.isNotEmpty;

    final Widget body;
    if (found) {
      const from = 0;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (
            var i = from;
            i < lyrics.lines.length && i < from + _pageLines;
            i++
          )
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                lyrics.lines[i].text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: LyricsText.style.copyWith(
                  color: i == lyrics.currentIndex
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.55),
                  fontSize: AppTextSize.lyricsCardLine,
                ),
              ),
            ),
        ],
      );
    } else {
      body = Text(switch (lyrics.status) {
        LyricsStatus.loading || LyricsStatus.idle => tr.lookingForLyrics,
        _ => tr.noLyrics,
      }, style: const TextStyle(color: playerTextDim));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: card,
        borderRadius: BorderRadius.circular(_cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: found ? () => _Panes.read(context).open(_Pane.lyrics) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr.lyrics,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: AppTextSize.subtitle,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  body,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
