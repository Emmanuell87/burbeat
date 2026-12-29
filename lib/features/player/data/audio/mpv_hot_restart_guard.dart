// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../core/utils/logging.dart';

typedef _SetWakeupCallbackC =
    Void Function(Pointer<Void> ctx, Pointer<Void> cb, Pointer<Void> data);
typedef _SetWakeupCallbackDart =
    void Function(Pointer<Void> ctx, Pointer<Void> cb, Pointer<Void> data);

// Debug-only fixes for the app crashing on hot restart (access violation,
// no Dart error).
//
// A hot restart kills the Dart isolate but not the libmpv players it
// created. Each one still has a wakeup callback that points into the dead
// isolate (a media_kit `NativeCallable`), and any call to it crashes the
// process (Dart 3.9 ignored such calls; Dart 3.14 doesn't). Two moments call
// it:
// - while the old isolate goes away, if a player is playing (it wakes up
//   many times per second): see [detachMpvPlayersOnShutdown];
// - when media_kit (in debug) quits the orphans on the next start, since
//   quitting wakes them up: see [detachOrphanedMpvPlayers].
//
// Both read the buffer where media_kit's NativeReferenceHolder keeps the live
// players (its address is saved in a temp file named after the process id)
// and leave it untouched, so media_kit still disposes them.

/// Detaches the callbacks of the players a hot restart left behind, before
/// media_kit quits them. Call it before `MediaKit.ensureInitialized()`.
///
/// Covers Android, and Windows if [detachMpvPlayersOnShutdown] didn't run.
void detachOrphanedMpvPlayers() {
  if (!kDebugMode) return;
  final String library;
  if (Platform.isWindows) {
    library = 'libmpv-2.dll';
  } else if (Platform.isAndroid) {
    library = 'libmpv.so';
  } else {
    return;
  }
  try {
    // Must match media_kit's NativeReferenceHolder (1.2.x).
    const bufferSize = 512;
    final file = File(
      p.join(
        Directory.systemTemp.path,
        'com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
      ),
    );
    if (!file.existsSync()) return; // first start of this process
    final address = int.tryParse(file.readAsStringSync().trim());
    if (address == null || address == 0) return;

    final buffer = Pointer<IntPtr>.fromAddress(address);
    final handles = [
      for (var i = 0; i < bufferSize; i++)
        if (buffer[i] != 0) buffer[i],
    ];
    if (handles.isEmpty) return;

    final setWakeupCallback = DynamicLibrary.open(library)
        .lookupFunction<_SetWakeupCallbackC, _SetWakeupCallbackDart>(
          'mpv_set_wakeup_callback',
        );
    for (final handle in handles) {
      setWakeupCallback(Pointer.fromAddress(handle), nullptr, nullptr);
    }
    logD('[mpv] detached ${handles.length} player(s) left by a hot restart');
  } catch (e) {
    logW('[mpv] could not detach players left by a hot restart: $e');
  }
}

/// Keeps the finalizer and its object alive until the isolate shuts down.
final class _IsolateLifetime implements Finalizable {}

final _isolateLifetime = _IsolateLifetime();
NativeFinalizer? _onShutdown;

/// Windows: detaches the callbacks of every live player while this isolate
/// shuts down (a hot restart or closing the app), before they are freed.
///
/// A Dart finalizer can't do it (no Dart runs by then), so it's a
/// NativeFinalizer that calls `AppDetachMpvPlayers` from the runner
/// (windows/runner/mpv_hot_restart.cpp).
void detachMpvPlayersOnShutdown() {
  if (!kDebugMode || !Platform.isWindows || _onShutdown != null) return;
  try {
    final callback = DynamicLibrary.executable()
        .lookup<NativeFinalizerFunction>('AppDetachMpvPlayers');
    _onShutdown = NativeFinalizer(callback)..attach(_isolateLifetime, nullptr);
  } catch (e) {
    logW('[mpv] could not watch for hot restarts: $e');
  }
}
