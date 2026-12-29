// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../library/state/library_model.dart';
import '../state/song_downloads.dart';

/// The button of a song that may not be in the library (a search result, the
/// one playing), showing where it stands and doing what comes next: a ♡ with a
/// + keeps it in the library (a ✓ tells it did); kept (a lit ♡; with the mouse
/// on it, and always on the phone, the download arrow), it downloads it; waiting in the queue (clock)
/// or downloading (a progress ring; × on hover), it cancels it; downloaded, a
/// full ♥. A download that failed leaves a warning until it's tried again:
/// where no message is seen, it's all that tells.
class KeepButton extends StatefulWidget {
  const KeepButton({
    super.key,
    required this.videoId,
    required this.onKeep,
    required this.onDownload,
    this.color,
    this.lit,
    this.size = AppIconSize.action,
  });

  final String videoId;

  /// Adds it to the library, without downloading it.
  final VoidCallback onKeep;

  /// Queues the song (the caller shows how it went).
  final VoidCallback onDownload;

  /// Of the ♡ of a song that isn't kept.
  final Color? color;

  /// Of the ones of a song that is; the brand's if not given.
  final Color? lit;

  /// Of its icon.
  final double size;

  /// After keeping a song, how long the ✓ stays, and until it can be
  /// downloaded: a double click, or tap, only keeps it.
  static const Duration rest = Duration(milliseconds: 900);

  @override
  State<KeepButton> createState() => _KeepButtonState();
}

class _KeepButtonState extends State<KeepButton> {
  bool _hover = false;
  Timer? _resting;

  void _keep() {
    widget.onKeep();
    _resting?.cancel();
    _resting = Timer(KeepButton.rest, () => setState(() => _resting = null));
  }

  @override
  void didUpdateWidget(KeepButton old) {
    super.didUpdateWidget(old);
    if (old.videoId != widget.videoId) {
      _resting?.cancel();
      _resting = null;
    }
  }

  @override
  void dispose() {
    _resting?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: _button(context),
  );

  Widget _button(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final lit = widget.lit ?? colors.brand;
    final id = widget.videoId;
    final (kept, downloaded) = context.select<LibraryModel, (bool, bool)>((l) {
      final song = l.find(id);
      return (song != null, song != null && !song.isStream);
    });
    final (status, progress, failed) = context
        .select<SongDownloads, (DownloadStatus?, double, bool)>(
          (d) => (d.statusOf(id), d.progressOf(id), d.failed(id)),
        );
    void cancel() => context.read<SongDownloads>().cancel(id);

    if (downloaded) {
      return IconButton(
        icon: Icon(Icons.favorite, color: lit, size: widget.size),
        tooltip: tr.downloaded,
        onPressed: null,
      );
    }
    switch (status) {
      case null when kept:
        final resting = _resting != null;
        return IconButton(
          icon: Icon(
            resting
                ? LucideIcons.check
                : failed
                ? LucideIcons300.circleAlert
                : (_hover || FormFactor.isMobile)
                ? LucideIcons300.download
                : Icons.favorite_border,
            size: widget.size,
          ),
          color: lit,
          disabledColor: lit,
          tooltip: resting
              ? tr.inLibrary
              : failed
              ? tr.couldntDownload
              : tr.inLibraryDownloadIt,
          onPressed: resting ? null : widget.onDownload,
        );
      case null:
        return IconButton(
          icon: Icon(LucideIcons300.heartPlus, size: widget.size),
          color: widget.color ?? colors.textSecondary,
          tooltip: tr.addToLibrary,
          onPressed: _keep,
        );
      case DownloadStatus.queued:
        return IconButton(
          icon: Icon(
            LucideIcons300.clock,
            color: colors.textSecondary,
            size: widget.size,
          ),
          tooltip: tr.queuedClickToCancel,
          onPressed: cancel,
        );
      case DownloadStatus.downloading:
        return IconButton(
          icon: _hover
              ? Icon(
                  LucideIcons.x,
                  color: colors.textSecondary,
                  size: widget.size,
                )
              : SizedBox.square(
                  dimension: widget.size,
                  child: CircularProgressIndicator(
                    // Spins until the server reports progress.
                    value: progress > 0 ? progress : null,
                    strokeWidth: 2,
                    color: lit,
                    backgroundColor: lit.withValues(alpha: 0.2),
                  ),
                ),
          tooltip: tr.cancelDownload,
          onPressed: cancel,
        );
    }
  }
}
