// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#ifndef RUNNER_TITLE_STRIP_H_
#define RUNNER_TITLE_STRIP_H_

#include <windows.h>

#include <optional>

// The app draws its own title bar (its top strip, with the window's buttons
// at the right end), so the Flutter view reaches the window's top edge.
// Windows has to be told that the window is still resized from there.
//
// It isn't told where the maximize button is, on purpose: it would open its
// layouts over it, and close them when the mouse comes back from them.
class TitleStrip {
 public:
  void Install(HWND window, HWND flutter_view);

  // Whether the app is drawing it now: not in the miniplayer, the bubble or
  // full screen.
  void Set(bool on);

  // Call with every message of the window; an answer ends it.
  std::optional<LRESULT> Handle(UINT message, LPARAM lparam) const;

 private:
  static LRESULT CALLBACK ViewProc(HWND view, UINT message, WPARAM wparam,
                                   LPARAM lparam, UINT_PTR id, DWORD_PTR self);

  // One of the top edge's, or HTNOWHERE: the app's.
  LRESULT PartAt(POINT on_screen) const;

  HWND window_ = nullptr;
  bool on_ = false;
};

#endif  // RUNNER_TITLE_STRIP_H_
