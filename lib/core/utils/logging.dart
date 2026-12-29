// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// ── ANSI colors (debug console only) ─────────────────────────────────────────
const _reset = '\x1B[0m';
const _red = '\x1B[31m';
const _green = '\x1B[32m';
const _yellow = '\x1B[33m';
const _blue = '\x1B[34m';

// ── Persistent file log ───────────────────────────────────────────────────────
// Max size before rotating (keeping the last half as an archive).
const _maxBytes = 512 * 1024; // 512 KB

IOSink? _sink;
File? _logFile;
bool _initializing = false;

/// Call once at app start (before any log call) to open the log file.
/// Safe to call multiple times; subsequent calls are no-ops.
Future<void> initFileLog() async {
  if (_sink != null || _initializing) return;
  _initializing = true;
  try {
    final dir = await getApplicationDocumentsDirectory();
    _logFile = File('${dir.path}/burbeat.log');

    // Rotate if the file is too large: keep the second half as the new file.
    if (await _logFile!.exists()) {
      final size = await _logFile!.length();
      if (size > _maxBytes) {
        final bytes = await _logFile!.readAsBytes();
        await _logFile!.writeAsBytes(bytes.sublist(bytes.length ~/ 2));
      }
    }

    _sink = _logFile!.openWrite(mode: FileMode.append);
    _fileWrite('[INFO][Burbeat] ── log opened ──');
  } catch (e) {
    // If we can't open the file, degrade gracefully to console-only.
    if (kDebugMode) print('[WARN][Burbeat] Could not open log file: $e');
  } finally {
    _initializing = false;
  }
}

void _fileWrite(String line) {
  final ts = DateTime.now().toIso8601String();
  _sink?.writeln('$ts $line');
}

// ── Public API ────────────────────────────────────────────────────────────────

void logI(String msg, {String name = 'Burbeat'}) {
  if (kDebugMode) print('$_green[INFO][$name] $msg$_reset');
  _fileWrite('[INFO][$name] $msg');
}

void logD(String msg, {String name = 'Burbeat'}) {
  if (kDebugMode) print('$_blue[DEBUG][$name] $msg$_reset');
  _fileWrite('[DEBUG][$name] $msg');
}

void logW(String msg, {String name = 'Burbeat'}) {
  if (kDebugMode) print('$_yellow[WARN][$name] $msg$_reset');
  _fileWrite('[WARN][$name] $msg');
}

void logE(
  String msg, {
  String name = 'Burbeat',
  Object? error,
  StackTrace? stackTrace,
}) {
  if (kDebugMode) {
    print('$_red[ERROR][$name] $msg$_reset');
    if (error != null) print('$_red    ↳ $error$_reset');
    if (stackTrace != null) print('$_red$stackTrace$_reset');
  }
  _fileWrite('[ERROR][$name] $msg');
  if (error != null) _fileWrite('    ↳ $error');
  if (stackTrace != null) _fileWrite(stackTrace.toString());
}

/// Returns the path to the log file, or null if it was never opened.
String? get logFilePath => _logFile?.path;
