// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#ifndef RUNNER_ZERO_SCAN_CODE_FIX_H_
#define RUNNER_ZERO_SCAN_CODE_FIX_H_

#include <windows.h>

// Windows 11's clipboard history (Windows + V) pastes by sending Ctrl+V
// key messages with no scan code. Flutter takes a key's identity from the
// scan code, so Ctrl and V both came out as the same unknown key, Ctrl was
// let go before V, and nothing was pasted (flutter/flutter#143997; the
// engine's fix, flutter/flutter#197173, isn't released). Fills the
// missing scan code from the virtual key on the Flutter view's messages.
void InstallZeroScanCodeFix(HWND flutter_view);

#endif  // RUNNER_ZERO_SCAN_CODE_FIX_H_
