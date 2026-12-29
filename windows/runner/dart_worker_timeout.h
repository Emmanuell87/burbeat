// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#ifndef RUNNER_DART_WORKER_TIMEOUT_H_
#define RUNNER_DART_WORKER_TIMEOUT_H_

// Debug only: keeps the Dart VM's idle worker threads alive, so `flutter
// run` doesn't lose the app ("Lost connection to device").
//
// Dart SDK bug dart-lang/sdk#65118 (fixed in Dart after 3.14): on Windows
// a worker thread that retires after --worker_timeout_millis (5 s) cancels
// the socket read it posted, and the VM reads that as the debugger's
// connection closing. Flutter doesn't accept that flag in --dart-flags, so
// this sets it in the engine itself, found by name in its debug symbols
// (flutter_windows.dll.pdb, copied beside the DLL in Debug builds).
// Without the symbols it does nothing. Call it before Flutter starts.
// Remove it once Flutter ships a Dart with the fix.
void KeepDartWorkersAlive();

#endif  // RUNNER_DART_WORKER_TIMEOUT_H_
