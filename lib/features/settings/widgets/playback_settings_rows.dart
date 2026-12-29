// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/platform/disk_space.dart';
import '../../downloads/state/downloads_upgrade.dart';
import '../../downloads/state/songs_folder.dart';
import '../../library/state/library_model.dart';
import '../../streaming/stream_songs.dart';
import '../state/playback_settings.dart';
import 'settings_row.dart';
import 'songs_folder_row.dart';

/// Playback: the radio after a search, "Keep playing" when a list ends,
/// every song at the same volume, and the silence at songs' ends skipped.
class PlaybackRows extends StatelessWidget {
  const PlaybackRows({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PlaybackSettings>();
    return Column(
      children: [
        _SwitchRow(
          title: tr.radioAfterSearch,
          subtitle: tr.radioAfterSearchAbout,
          value: prefs.radioAfterSearch,
          onChanged: prefs.setRadioAfterSearch,
        ),
        _SwitchRow(
          title: tr.keepPlaying,
          subtitle: tr.keepPlayingAbout,
          value: prefs.keepPlaying,
          onChanged: prefs.setKeepPlaying,
        ),
        // One setting: off, or every song at one of the levels.
        SettingsRow(
          title: tr.normalizeVolume,
          subtitle: prefs.normalizeVolume
              ? tr.normalizedTo(prefs.loudness.detail)
              : tr.notNormalized,
          trailingWidget: Choice<Loudness?>(
            options: [
              (null, tr.off),
              for (final l in Loudness.values) (l, l.label),
            ],
            value: prefs.normalizeVolume ? prefs.loudness : null,
            onChanged: (level) async {
              if (level == null) return prefs.setNormalizeVolume(false);
              await prefs.setLoudness(level);
              if (!prefs.normalizeVolume) await prefs.setNormalizeVolume(true);
            },
          ),
        ),
        _SwitchRow(
          title: tr.skipSilence,
          subtitle: tr.skipSilenceAbout,
          value: prefs.skipSilence,
          onChanged: prefs.setSkipSilence,
        ),
      ],
    );
  }
}

/// Streaming quality: on the phone apart for Wi‑Fi and mobile data; on
/// desktop one.
class StreamingQualityRows extends StatelessWidget {
  const StreamingQualityRows({super.key, required this.mobile});

  /// The phone's rows (with mobile data), or desktop's.
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PlaybackSettings>();
    Widget row(
      String title,
      StreamQuality value,
      Future<void> Function(StreamQuality) set,
    ) => SettingsRow(
      title: title,
      subtitle: value.detail,
      trailingWidget: Choice<StreamQuality>(
        options: [for (final q in StreamQuality.values) (q, q.label)],
        value: value,
        onChanged: set,
      ),
    );
    return Column(
      children: [
        if (mobile) ...[
          row(tr.onWifi, prefs.streamQualityWifi, prefs.setStreamQualityWifi),
          row(
            tr.onMobileData,
            prefs.streamQualityMobile,
            prefs.setStreamQualityMobile,
          ),
        ] else
          row(
            tr.streamingQuality,
            prefs.streamQualityWifi,
            prefs.setStreamQualityWifi,
          ),
      ],
    );
  }
}

/// Download quality (YouTube's own Opus streams), and bringing the
/// downloads saved in another quality to it, up or down.
class DownloadQualityRows extends StatefulWidget {
  const DownloadQualityRows({super.key});

  @override
  State<DownloadQualityRows> createState() => _DownloadQualityRowsState();
}

class _DownloadQualityRowsState extends State<DownloadQualityRows> {
  /// What updating would free (or take), for [_estimated] songs in
  /// [_estimatedFor]'s quality.
  int? _saving;
  String? _estimatedFor;
  int _estimated = -1;

  void _estimate(DownloadsUpgrade upgrade, int left) {
    if (_estimatedFor == upgrade.quality && _estimated == left) return;
    _estimatedFor = upgrade.quality;
    _estimated = left;
    _saving = null;
    upgrade.estimateSaving().then((bytes) {
      if (mounted && _estimatedFor == upgrade.quality) {
        setState(() => _saving = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PlaybackSettings>();
    final upgrade = context.watch<DownloadsUpgrade>();
    context.watch<LibraryModel>(); // what's pending changes with it
    final left = upgrade.left;
    final target = prefs.downloadQuality;
    if (!upgrade.isRunning) _estimate(upgrade, left);
    final String subtitle;
    if (upgrade.isRunning) {
      subtitle = tr.updatingOf(upgrade.done + 1, upgrade.total);
    } else if (upgrade.stoppedBecause != null) {
      subtitle = upgrade.stoppedBecause!;
    } else if (left == 0) {
      subtitle = tr.allDownloadsIn(target.label);
    } else {
      final songs = tr.songsNotIn(left, target.label);
      final saving = _saving;
      final size = saving == null || saving.abs() < (1 << 20)
          ? ''
          : saving > 0
          ? ' · ${tr.freesAbout(sizeLabel(saving))}'
          : ' · ${tr.takesAbout(sizeLabel(-saving))}';
      final skipped = upgrade.skipped > 0
          ? ' · ${tr.couldntBeUpdated(upgrade.skipped)}'
          : '';
      subtitle = '$songs$size$skipped';
    }
    return Column(
      children: [
        SettingsRow(
          title: tr.downloadQuality,
          subtitle: target == StreamQuality.high
              ? tr.originalQuality(target.detail)
              : target.detail,
          trailingWidget: Choice<StreamQuality>(
            options: [for (final q in StreamQuality.values) (q, q.label)],
            value: target,
            onChanged: prefs.setDownloadQuality,
          ),
        ),
        SettingsRow(
          title: tr.updateDownloads,
          subtitle: subtitle,
          trailingWidget: upgrade.isRunning
              ? OutlinedButton(onPressed: upgrade.stop, child: Text(tr.stop))
              : OutlinedButton(
                  onPressed: left == 0 ? null : upgrade.start,
                  child: Text(tr.update),
                ),
        ),
      ],
    );
  }
}

/// Mobile data (phone): streaming and downloads there, and the size of
/// album art.
class MobileDataRows extends StatelessWidget {
  const MobileDataRows({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PlaybackSettings>();
    return Column(
      children: [
        _SwitchRow(
          title: tr.streamOnMobile,
          subtitle: tr.streamOnMobileAbout,
          value: prefs.streamOnMobile,
          onChanged: prefs.setStreamOnMobile,
        ),
        _SwitchRow(
          title: tr.downloadOnMobile,
          value: prefs.downloadOnMobile,
          onChanged: prefs.setDownloadOnMobile,
        ),
        SettingsRow(
          title: tr.artOnMobile,
          subtitle: prefs.smallArtOnMobile ? tr.smallToSaveData : tr.fullSize,
          trailingWidget: Choice<bool>(
            options: [(false, tr.fullArt), (true, tr.smallArt)],
            value: prefs.smallArtOnMobile,
            onChanged: prefs.setSmallArtOnMobile,
          ),
        ),
      ],
    );
  }
}

/// Storage: a bar of what downloads and the streaming cache take and
/// what's free; the streaming cache (the streamed songs' covers and, on
/// desktop, the songs the server keeps: this computer's), cleared
/// together; and on desktop the server cache's limit.
class StorageRows extends StatefulWidget {
  const StorageRows({super.key, required this.serverCache});

  /// Whether the streaming cache counts the server's songs (desktop).
  final bool serverCache;

  /// The limits offered for the server's cache, in MB.
  static const limitsMb = [256, 512, 1024, 2048, 5120, 10240, 20480];

  @override
  State<StorageRows> createState() => _StorageRowsState();
}

class _StorageRowsState extends State<StorageRows> {
  int? _downloads;
  int? _covers;
  int? _free;
  ServerCache? _server;
  bool _serverAsked = false;

  /// The limit being dragged, before it's sent.
  int? _limitIndex;

  late final StreamSongs _streams = context.read<StreamSongs>();

  @override
  void initState() {
    super.initState();
    _measure();
  }

  Future<void> _measure() async {
    final songs = context.read<LibraryModel>().songs;
    var total = 0;
    var dir = context.read<SongsFolder?>()?.path;
    for (final s in songs) {
      try {
        total += await File(s.filePath).length();
        dir ??= File(s.filePath).parent.path;
      } catch (_) {}
    }
    final covers = await _streams.coversSize();
    final free = await freeSpaceAt(dir ?? Directory.systemTemp.path);
    final server = widget.serverCache ? await _streams.serverCache() : null;
    if (!mounted) return;
    setState(() {
      _downloads = total;
      _covers = covers;
      _free = free;
      _server = server;
      _serverAsked = true;
    });
  }

  Future<void> _clear() async {
    await _streams.clearCovers();
    final covers = await _streams.coversSize();
    final server = widget.serverCache
        ? await _streams.serverCache(clear: true)
        : null;
    if (!mounted) return;
    setState(() {
      _covers = covers;
      _server = server;
    });
  }

  Future<void> _setLimit(int index) async {
    final server = await _streams.serverCache(
      limitMb: StorageRows.limitsMb[index],
    );
    if (!mounted) return;
    setState(() {
      _limitIndex = null;
      if (server != null) _server = server;
    });
  }

  int get _cache => (_covers ?? 0) + (_server?.used ?? 0);

  /// "40 MB", or "340 MB of 1.0 GB" with the server's songs.
  String _cacheLabel() {
    if (_covers == null || !_serverAsked) return '…';
    final server = _server;
    if (!widget.serverCache || server == null) return sizeLabel(_cache);
    return tr.sizeOf(sizeLabel(_cache), sizeLabel(server.max));
  }

  /// The offered limit nearest to the server's.
  int _indexOf(int bytes) {
    final mb = bytes >> 20;
    var best = 0;
    for (var i = 0; i < StorageRows.limitsMb.length; i++) {
      if ((StorageRows.limitsMb[i] - mb).abs() <
          (StorageRows.limitsMb[best] - mb).abs()) {
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final count = context.select<LibraryModel, int>((l) => l.songs.length);
    final server = _server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_downloads != null)
          _StorageBar(downloads: _downloads!, cache: _cache, free: _free),
        SettingsRow(
          title: tr.downloads,
          subtitle: tr.songs(count),
          trailing: _downloads == null ? '…' : sizeLabel(_downloads!),
        ),
        SongsFolderRow(onMoved: _measure),
        SettingsRow(
          title: tr.streamingCache,
          subtitle: !widget.serverCache
              ? tr.cacheCovers
              : _serverAsked && server == null
              ? tr.cacheServerOffline
              : tr.cacheSongs,
          trailing: _cacheLabel(),
          trailingWidget: OutlinedButton(
            onPressed: _cache > 0 ? _clear : null,
            child: Text(tr.clear),
          ),
        ),
        if (widget.serverCache && server != null) ...[
          SettingsRow(
            title: tr.cacheLimit,
            subtitle: tr.cacheLimitAbout,
            trailing: sizeLabel(
              _limitIndex == null
                  ? server.max
                  : StorageRows.limitsMb[_limitIndex!] << 20,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Slider(
              value: (_limitIndex ?? _indexOf(server.max)).toDouble(),
              max: StorageRows.limitsMb.length - 1.0,
              divisions: StorageRows.limitsMb.length - 1,
              onChanged: (v) => setState(() => _limitIndex = v.round()),
              onChangeEnd: (v) => _setLimit(v.round()),
            ),
          ),
        ],
      ],
    );
  }
}

/// What downloads and the streaming cache take, and what's free, as one
/// bar with its legend.
class _StorageBar extends StatelessWidget {
  const _StorageBar({
    required this.downloads,
    required this.cache,
    required this.free,
  });

  final int downloads;
  final int cache;
  final int? free;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final accent = Theme.of(context).colorScheme.primary;
    final rest = colors.textPrimary.withValues(alpha: 0.12);
    final parts = [
      (downloads, accent, tr.downloads),
      (cache, colors.success, tr.cache),
      if (free != null) (free!, rest, tr.free),
    ];
    final total = parts.fold<int>(0, (t, p) => t + p.$1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (final (bytes, color, _) in parts)
                    if (bytes > 0)
                      Expanded(
                        // At least a sliver, so a small part still shows.
                        flex: total == 0
                            ? 1
                            : (bytes * 1000 ~/ total).clamp(8, 1000),
                        child: ColoredBox(color: color),
                      ),
                  if (total == 0) Expanded(child: ColoredBox(color: rest)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final (bytes, color, label) in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$label ${sizeLabel(bytes)}',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: AppTextSize.meta,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "18 MB", "2.3 GB" for [bytes].
String sizeLabel(int bytes) {
  const mb = 1024 * 1024;
  if (bytes < mb) return '${(bytes / 1024).round()} KB';
  if (bytes < 1024 * mb) return '${(bytes / mb).round()} MB';
  return '${(bytes / (1024 * mb)).toStringAsFixed(1)} GB';
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final Future<void> Function(bool) onChanged;

  @override
  Widget build(BuildContext context) => SettingsRow(
    title: title,
    subtitle: subtitle,
    onTap: () => onChanged(!value),
    trailingWidget: Switch(value: value, onChanged: onChanged),
  );
}

/// A few options side by side, the chosen one lit (a segmented choice).
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  /// Each option's value and label.
  final List<(T, String)> options;
  final T value;
  final Future<void> Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.textPrimary.withValues(alpha: 0.15)),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (option, label) in options)
            Material(
              color: option == value
                  ? accent.withValues(alpha: 0.18)
                  : Colors.transparent,
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: option == value ? null : () => onChanged(option),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: option == value ? accent : colors.textSecondary,
                      fontSize: AppTextSize.meta,
                      fontWeight: option == value
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
