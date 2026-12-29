// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#include "title_strip.h"

#include <commctrl.h>
#include <windowsx.h>

#pragma comment(lib, "comctl32.lib")

namespace {

constexpr UINT_PTR kSubclassId = 0x7157;

// Logical pixels from the top that resize the window, and from the corners.
constexpr double kEdge = 5;
constexpr double kCorner = 12;

POINT PointOf(LPARAM lparam) {
  return {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
}

}  // namespace

void TitleStrip::Install(HWND window, HWND flutter_view) {
  window_ = window;
  if (flutter_view != nullptr) {
    SetWindowSubclass(flutter_view, ViewProc, kSubclassId,
                      reinterpret_cast<DWORD_PTR>(this));
  }
}

void TitleStrip::Set(bool on) { on_ = on; }

// The view covers the whole window: where it isn't the app's, it lets the
// window itself answer.
LRESULT CALLBACK TitleStrip::ViewProc(HWND view, UINT message, WPARAM wparam,
                                      LPARAM lparam, UINT_PTR id,
                                      DWORD_PTR self) {
  if (message == WM_NCHITTEST &&
      reinterpret_cast<TitleStrip*>(self)->PartAt(PointOf(lparam)) !=
          HTNOWHERE) {
    return HTTRANSPARENT;
  }
  if (message == WM_NCDESTROY) RemoveWindowSubclass(view, ViewProc, id);
  return DefSubclassProc(view, message, wparam, lparam);
}

LRESULT TitleStrip::PartAt(POINT at) const {
  RECT area;
  if (!on_ || IsZoomed(window_) || !ScreenToClient(window_, &at) ||
      !GetClientRect(window_, &area) || !PtInRect(&area, at)) {
    return HTNOWHERE;
  }
  const double scale = GetDpiForWindow(window_) / 96.0;
  if (at.y >= kEdge * scale) return HTNOWHERE;
  if (at.x < kCorner * scale) return HTTOPLEFT;
  if (at.x >= area.right - kCorner * scale) return HTTOPRIGHT;
  return HTTOP;
}

std::optional<LRESULT> TitleStrip::Handle(UINT message, LPARAM lparam) const {
  if (message != WM_NCHITTEST) return std::nullopt;
  const LRESULT part = PartAt(PointOf(lparam));
  if (part == HTNOWHERE) return std::nullopt;
  return part;
}
