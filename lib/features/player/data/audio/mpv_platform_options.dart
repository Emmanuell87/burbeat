// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:media_kit/media_kit.dart';

/// mpv settings that differ per platform. Await it before the first track
/// opens: the audio output is chosen when it's created.
///
/// Android: mpv's default output (OpenSL ES) asks Android for low latency,
/// so the music went through the fast output meant for games (4 ms cycles):
/// our audio thread woke ~170 times a second and audioserver, the system
/// mixer, worked about 10 points of a core harder. The AudioTrack output
/// goes through the deep-buffer output meant for music, like other music
/// apps. Measured on a Galaxy A55 (Android 16): same CPU in the app, about
/// a quarter less in audioserver. It sends float samples, so mpv doesn't
/// convert them to 16 bits.
///
/// Every platform: a song heard by streaming comes over the network, so a
/// cut connection (mobile data) reconnects instead of ending the song.
/// Local files ignore it.
///
/// Every platform: an open over the network that doesn't answer (the PC
/// away, a stream that hangs) gives up after [networkTimeout] instead of
/// mpv's minute. The phone crashed twice inside mpv when another song
/// opened over one of those still hanging; the shorter the wait, the
/// less often that can happen.
const networkTimeout = Duration(seconds: 15);

Future<void> applyPlatformAudioOptions(Player player) async {
  final native = player.platform;
  if (native is! NativePlayer) return;
  await native.setProperty(
    'stream-lavf-o',
    'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,'
        'reconnect_delay_max=5',
  );
  await native.setProperty('network-timeout', '${networkTimeout.inSeconds}');
  // Gapless: one song into the next with no gap (the next one waits in
  // mpv's playlist, see PlayerStateModel.preloadNext). "yes" keeps the
  // audio output as it is even if the next song's rate differs (it's
  // resampled), so it never stops to reopen between songs.
  await native.setProperty('gapless-audio', 'yes');
  if (!Platform.isAndroid) return;
  await native.setProperty('ao', 'audiotrack');
  await native.setProperty('audiotrack-pcm-float', 'yes');
}
