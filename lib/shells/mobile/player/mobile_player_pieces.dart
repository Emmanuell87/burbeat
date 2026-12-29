// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of 'mobile_player_page.dart';

// The player's pieces: top bar, artwork, titles and the row under them.

class _TopBar extends StatelessWidget {
  const _TopBar({this.minimize = true});

  /// Minimize at the start; without it (landscape, where it's on the
  /// artwork) the same room stays empty, so the title keeps centered.
  final bool minimize;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerStateModel>();
    final queue = context.watch<QueueStateModel>();
    final from = queue.playingFrom;
    final song = queue.current;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
      child: Row(
        children: [
          if (minimize)
            IconButton(
              tooltip: tr.minimizePlayer,
              onPressed: player.toggleMinimized,
              icon: const Icon(
                LucideIcons.chevronDown,
                size: AppIconSize.touch,
                color: Colors.white,
              ),
            )
          else
            const SizedBox(width: 48),
          Expanded(
            child: from == null
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      Text(
                        tr.playingFrom(placeShown(from).kind),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: playerTextDim,
                          fontSize: AppTextSize.meta,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        placeShown(from).name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: AppTextSize.body,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
          if (song != null)
            SongMenuButton(
              song: song,
              screenContext: context,
              iconColor: Colors.white,
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// Minimize over the corner of the artwork (or the lyrics), in landscape:
/// a dark circle so it reads on any cover.
class _MinimizeOnArt extends StatelessWidget {
  const _MinimizeOnArt();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tr.minimizePlayer,
        onPressed: context.read<PlayerStateModel>().toggleMinimized,
        icon: const Icon(
          LucideIcons.chevronDown,
          size: AppIconSize.touch,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork();

  @override
  Widget build(BuildContext context) {
    final art = context.select<PlayerStateModel, String?>(
      (p) => p.backgroundUrl,
    );
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x73000000),
              blurRadius: 40,
              offset: Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: art != null
              ? Image.file(
                  File(art),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const _NoArtwork(),
                )
              : const _NoArtwork(),
        ),
      ),
    );
  }
}

class _NoArtwork extends StatelessWidget {
  const _NoArtwork();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white.withValues(alpha: 0.08),
    child: Icon(
      LucideIcons.eighthNotes,
      size: AppIconSize.artLarge * 2,
      color: Colors.white.withValues(alpha: 0.35),
    ),
  );
}

class _Titles extends StatelessWidget {
  const _Titles();

  @override
  Widget build(BuildContext context) {
    final title = context.select<PlayerStateModel, String>(
      (p) => p.title ?? '',
    );
    final author = context.select<PlayerStateModel, String>(
      (p) => p.author ?? '',
    );
    final song = context.select<QueueStateModel, Song?>((q) => q.current);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MarqueeText(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: AppTextSize.playerTitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              MarqueeText(
                author,
                style: const TextStyle(
                  color: playerTextDim,
                  fontSize: AppTextSize.subtitle,
                ),
              ),
            ],
          ),
        ),
        if (song != null) _Keep(song),
      ],
    );
  }
}

/// The ♡ of the song playing: keeps it in the library, then downloads it.
class _Keep extends StatelessWidget {
  const _Keep(this.song);

  final Song song;

  @override
  Widget build(BuildContext context) {
    // Taken out of the library while it plays from its file.
    if (!song.isStream &&
        !context.select<LibraryModel, bool>((l) => l.has(song.youtubeId))) {
      return const SizedBox.shrink();
    }
    return KeepButton(
      videoId: song.youtubeId,
      size: AppIconSize.large,
      color: Colors.white,
      lit: playerAccent,
      onKeep: () => addToLibrary(context, song),
      onDownload: () => downloadStreamedSong(context, song),
    );
  }
}

class _BottomRow extends StatelessWidget {
  const _BottomRow({
    this.showLyrics = false,
    this.showQueue = false,
    this.onToggleLyrics,
    this.onToggleQueue,
  });

  /// Landscape: whether the left panel shows the lyrics, or the queue.
  final bool showLyrics;
  final bool showQueue;
  final VoidCallback? onToggleLyrics;
  final VoidCallback? onToggleQueue;

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const _SleepTimerButton(),
        const Flexible(
          child: DevicesButton(
            sheet: true,
            size: AppIconSize.large,
            color: Colors.white,
            activeColor: playerAccent,
            showName: true,
          ),
        ),
        if (isLandscape)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: showLyrics ? tr.showArtwork : tr.showLyrics,
                onPressed: onToggleLyrics,
                icon: Icon(
                  LucideIcons300.micVocal,
                  size: AppIconSize.large,
                  color: showLyrics ? playerAccent : Colors.white,
                ),
              ),
              IconButton(
                tooltip: showQueue ? tr.showArtwork : tr.queue,
                onPressed: onToggleQueue,
                icon: Icon(
                  LucideIcons.listMusic,
                  size: AppIconSize.large,
                  color: showQueue ? playerAccent : Colors.white,
                ),
              ),
            ],
          )
        else
          IconButton(
            tooltip: tr.queue,
            onPressed: () => _Panes.read(context).open(_Pane.queue),
            icon: const Icon(
              LucideIcons.listMusic,
              size: AppIconSize.large,
              color: Colors.white,
            ),
          ),
      ],
    );
  }
}

class _SleepTimerButton extends StatelessWidget {
  const _SleepTimerButton();

  @override
  Widget build(BuildContext context) {
    final remaining = context.select<PlayerStateModel, Duration?>(
      (p) => p.sleepRemaining,
    );
    final atEnd = context.select<PlayerStateModel, bool>(
      (p) => p.sleepAtTrackEnd,
    );
    final active = remaining != null || atEnd;
    return TextButton(
      onPressed: () => showSleepTimerSheet(context),
      style: TextButton.styleFrom(
        foregroundColor: active ? playerAccent : Colors.white,
        padding: const EdgeInsets.all(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.timer,
            size: AppIconSize.large,
            semanticLabel: tr.sleepTimer,
          ),
          if (active) ...[
            const SizedBox(width: 6),
            Text(
              atEnd ? tr.endOfTrackShort : formatTime(remaining!),
              style: const TextStyle(
                fontSize: AppTextSize.meta,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
