// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#ifndef RUNNER_OPENED_AGAIN_H_
#define RUNNER_OPENED_AGAIN_H_

#include <windows.h>

// The app opened while it's already open. From a shortcut, the one open
// comes to the front instead of a second one starting (both would write the
// same library). From its button in the taskbar, Windows activates its
// window or, active already, minimizes it; as the bubble neither shows
// anything, so the app is told too.

// At startup: true if the app was open (and was told): this process ends.
// Release builds only: a debug one can run beside the one in use.
bool HandOverToOpenApp();

// [window] is the app's main one: HandOverToOpenApp finds it.
void MarkAsOpenApp(HWND window);

// How [message] says the app was opened again; null if it doesn't.
const char* OpenedAgain(HWND window, UINT message, WPARAM wparam);

// Whether [message] would minimize the bubble (it can't be: nothing of it
// would be left on the screen).
bool MinimizesBubble(HWND window, UINT message, WPARAM wparam);

#endif  // RUNNER_OPENED_AGAIN_H_
