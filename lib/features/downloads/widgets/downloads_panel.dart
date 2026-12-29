// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../backup/state/library_backup_model.dart';
import '../../search/widgets/search_result_art.dart';
import '../state/song_downloads.dart';

/// While songs the user asked for download: how many, the current one's
/// progress, and a tap away from the list of them ([showDownloadsSheet]).
/// Takes no room otherwise.
class DownloadsRow extends StatelessWidget {
  const DownloadsRow({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final (count, progress) = context.select<SongDownloads, (int, double?)>((
      d,
    ) {
      final items = d.items;
      final first = items.firstOrNull;
      return (
        items.length,
        first?.status == DownloadStatus.downloading ? first!.progress : null,
      );
    });
    if (count == 0) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Padding(
      padding: padding,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.brand.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => showDownloadsSheet(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: Row(
              children: [
                Icon(
                  LucideIcons.download,
                  size: AppIconSize.action,
                  color: colors.brand,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr.downloadingSongs(count),
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: AppTextSize.rowSubtitle,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          // Waiting to start: no progress to show yet.
                          value: progress,
                          minHeight: 3,
                          color: colors.brand,
                          backgroundColor: colors.textPrimary.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  LucideIcons.chevronUp,
                  size: AppIconSize.action,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The songs downloading and waiting, each with a way to cancel it; under
/// them, how a backup's restore goes, if there's one. Closes by itself when
/// nothing is left.
Future<void> showDownloadsSheet(BuildContext context) {
  final colors = Theme.of(context).extension<CustomColors>()!;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: colors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const DownloadsSheet(),
  );
}

/// The list itself: the phone's sheet and the desktop's popup show it.
/// [onEmpty] closes what holds it (by default, the route it's in).
class DownloadsSheet extends StatefulWidget {
  const DownloadsSheet({super.key, this.compact = false, this.onEmpty});

  /// The desktop's smaller title and margins.
  final bool compact;
  final VoidCallback? onEmpty;

  @override
  State<DownloadsSheet> createState() => _DownloadsSheetState();
}

class _DownloadsSheetState extends State<DownloadsSheet> {
  bool _closing = false;

  /// Nothing left to show: closes, once.
  void _closeSoon() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final onEmpty = widget.onEmpty;
      onEmpty != null ? onEmpty() : Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final items = context.watch<SongDownloads>().items;
    // Not there in some tests (and nothing to say without it).
    final restore = context.watch<LibraryBackupModel?>();
    final restoring = restore != null && restore.left > 0;
    if (items.isEmpty) _closeSoon();
    final compact = widget.compact;
    final side = compact ? 16.0 : 20.0;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(side, compact ? 14 : 0, side, 8),
            child: Text(
              tr.downloads,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: compact
                    ? AppTextSize.title
                    : AppTextSize.sectionHeading,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Flexible(
            // Not a ListView: the desktop's popup asks for its width.
            child: SingleChildScrollView(
              // The popup scrolls with the primary controller already.
              primary: false,
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in items)
                    _DownloadTile(
                      key: ValueKey(item.videoId),
                      item: item,
                      colors: colors,
                      side: side,
                      artSize: compact ? 40 : 44,
                    ),
                ],
              ),
            ),
          ),
          if (restoring) ...[
            Divider(
              height: 1,
              indent: side,
              endIndent: side,
              color: colors.textPrimary.withValues(alpha: 0.1),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(side, 12, side, 16),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.refreshCw,
                    size: AppIconSize.small,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      restore.isRunning
                          ? tr.restoringBackup(restore.done, restore.total)
                          : tr.restoringBackupPaused(restore.left),
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: AppTextSize.rowSubtitle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DownloadTile extends StatelessWidget {
  const _DownloadTile({
    super.key,
    required this.item,
    required this.colors,
    required this.side,
    required this.artSize,
  });

  final DownloadItem item;
  final CustomColors colors;
  final double side;
  final double artSize;

  @override
  Widget build(BuildContext context) {
    final downloading = item.status == DownloadStatus.downloading;
    final title = item.title ?? tr.songFromALink;
    final state = downloading
        ? '${(item.progress * 100).round()}%'
        : tr.waiting;
    final author = item.author;
    return ListTile(
      contentPadding: EdgeInsets.only(left: side, right: 8),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SearchResultArt(url: item.artUrl, size: artSize),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: AppTextSize.rowTitle,
        ),
      ),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: state,
              style: TextStyle(
                color: downloading ? colors.brand : colors.textSecondary,
              ),
            ),
            if (author != null && author.isNotEmpty)
              TextSpan(text: ' · $author'),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: AppTextSize.rowSubtitle,
        ),
      ),
      trailing: IconButton(
        tooltip: tr.cancelDownload,
        onPressed: () => context.read<SongDownloads>().cancel(item.videoId),
        icon: Icon(
          LucideIcons.x,
          size: AppIconSize.action,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}
