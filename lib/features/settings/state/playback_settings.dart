// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/platform/network_watch.dart';

/// A streamed song's quality: YouTube's three Opus streams (without
/// Premium), as the server names them. Lowest first, as Settings shows them.
enum StreamQuality {
  low('~50 kbps'),
  normal('~70 kbps'),
  high('~135 kbps');

  const StreamQuality(this.detail);

  String get label => switch (this) {
    low => tr.low,
    normal => tr.normal,
    high => tr.high,
  };

  /// Its bitrate, for the Settings row.
  final String detail;

  static StreamQuality? byName(String? name) {
    for (final q in values) {
      if (q.name == name) return q;
    }
    return null;
  }
}

/// How loud "Normalize volume" brings every song: Spotify's levels.
enum Loudness {
  quiet(-19),
  normal(-14),
  loud(-11);

  const Loudness(this.lufs);

  String get label => switch (this) {
    quiet => tr.quiet,
    normal => tr.normalLoudness,
    loud => tr.loud,
  };

  /// The level songs are brought to (LUFS).
  final double lufs;

  /// For the Settings row.
  String get detail => switch (this) {
    quiet => tr.quieter,
    normal => tr.likeMostApps,
    loud => tr.louder,
  };

  static Loudness? byName(String? name) {
    for (final l in values) {
      if (l.name == name) return l;
    }
    return null;
  }
}

/// What Settings decides about playback, quality and mobile data, and
/// whether the phone is on mobile data now ([network]): the choices that
/// apply right now come from both ([streamQuality], [canStream]...).
///
/// Desktop has no mobile data: its choices are the Wi‑Fi ones.
class PlaybackSettings extends ChangeNotifier {
  PlaybackSettings(this._settings, {NetworkWatch? network})
    : network = network ?? NetworkWatch.none() {
    this.network.addListener(notifyListeners);
  }

  final SettingsService? _settings;

  /// Whether the phone is on mobile data.
  final NetworkWatch network;

  /// Similar songs follow a song played from a search (its radio).
  bool get radioAfterSearch => _settings?.radioAfterSearch ?? true;

  /// Similar songs follow when a list ends.
  bool get keepPlaying => _settings?.keepPlaying ?? true;

  /// Every song at the same loudness (each one's gain, measured by the PC).
  bool get normalizeVolume => _settings?.normalizeVolume ?? true;

  /// The silence at a song's ends is skipped (measured by the PC).
  bool get skipSilence => _settings?.skipSilence ?? true;

  /// How loud, normalized.
  Loudness get loudness =>
      Loudness.byName(_settings?.loudness) ?? Loudness.normal;

  StreamQuality get streamQualityWifi =>
      StreamQuality.byName(_settings?.streamQualityWifi) ?? StreamQuality.high;

  StreamQuality get streamQualityMobile =>
      StreamQuality.byName(_settings?.streamQualityMobile) ??
      StreamQuality.normal;

  /// The quality downloads are saved in: one of YouTube's Opus streams.
  StreamQuality get downloadQuality =>
      StreamQuality.byName(_settings?.downloadQuality) ?? StreamQuality.high;

  /// The search's small covers instead of the large ones, on mobile data.
  bool get smallArtOnMobile => _settings?.smallArtOnMobile ?? false;

  bool get streamOnMobile => _settings?.streamOnMobile ?? true;

  bool get downloadOnMobile => _settings?.downloadOnMobile ?? true;

  /// Whether the phone is on mobile data now.
  bool get onMobileData => network.onMobileData;

  /// The quality to stream in now.
  StreamQuality get streamQuality =>
      onMobileData ? streamQualityMobile : streamQualityWifi;

  /// Whether a song may be streamed now.
  bool get canStream => !onMobileData || streamOnMobile;

  /// Whether a song may be downloaded now.
  bool get canDownload => !onMobileData || downloadOnMobile;

  /// Whether to save small covers now.
  bool get smallArt => onMobileData && smallArtOnMobile;

  Future<void> setRadioAfterSearch(bool on) =>
      _set(() => _settings?.setRadioAfterSearch(on));
  Future<void> setKeepPlaying(bool on) =>
      _set(() => _settings?.setKeepPlaying(on));
  Future<void> setNormalizeVolume(bool on) =>
      _set(() => _settings?.setNormalizeVolume(on));
  Future<void> setSkipSilence(bool on) =>
      _set(() => _settings?.setSkipSilence(on));
  Future<void> setLoudness(Loudness level) =>
      _set(() => _settings?.setLoudness(level.name));
  Future<void> setStreamQualityWifi(StreamQuality q) =>
      _set(() => _settings?.setStreamQualityWifi(q.name));
  Future<void> setStreamQualityMobile(StreamQuality q) =>
      _set(() => _settings?.setStreamQualityMobile(q.name));
  Future<void> setDownloadQuality(StreamQuality q) =>
      _set(() => _settings?.setDownloadQuality(q.name));
  Future<void> setSmallArtOnMobile(bool on) =>
      _set(() => _settings?.setSmallArtOnMobile(on));
  Future<void> setStreamOnMobile(bool on) =>
      _set(() => _settings?.setStreamOnMobile(on));
  Future<void> setDownloadOnMobile(bool on) =>
      _set(() => _settings?.setDownloadOnMobile(on));

  Future<void> _set(Future<void>? Function() write) async {
    final done = write();
    notifyListeners();
    await done;
  }

  @override
  void dispose() {
    network.removeListener(notifyListeners);
    super.dispose();
  }
}
