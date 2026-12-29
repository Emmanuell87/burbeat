// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#include "zero_scan_code_fix.h"

#include <commctrl.h>

#pragma comment(lib, "comctl32.lib")

namespace {

constexpr UINT_PTR kSubclassId = 0x5C4E;

// The scan code given to the last key message without one: the character
// messages it produces (Ctrl+V gives one) carry none either.
UINT last_scan_code = 0;
bool last_extended = false;

// Keys whose scan code is "extended" (0xE0 prefix) even if MapVirtualKey
// doesn't say so for the generic virtual key: an injected Left arrow must
// not read as Numpad 4.
bool IsExtendedKey(WPARAM vk) {
  switch (vk) {
    case VK_INSERT:
    case VK_DELETE:
    case VK_HOME:
    case VK_END:
    case VK_PRIOR:
    case VK_NEXT:
    case VK_LEFT:
    case VK_RIGHT:
    case VK_UP:
    case VK_DOWN:
    case VK_NUMLOCK:
    case VK_RCONTROL:
    case VK_RMENU:
    case VK_LWIN:
    case VK_RWIN:
    case VK_APPS:
    case VK_DIVIDE:
    case VK_SNAPSHOT:
      return true;
    default:
      return false;
  }
}

// [lparam] with scan code [scan] (bits 16-23) and the extended flag (bit 24).
LPARAM WithScanCode(LPARAM lparam, UINT scan, bool extended) {
  LPARAM out = lparam & ~(static_cast<LPARAM>(0xFF) << 16);
  out |= static_cast<LPARAM>(scan & 0xFF) << 16;
  if (extended) out |= static_cast<LPARAM>(1) << 24;
  return out;
}

LRESULT CALLBACK FillScanCode(HWND hwnd, UINT message, WPARAM wparam,
                              LPARAM lparam, UINT_PTR, DWORD_PTR) {
  const UINT scan = (lparam >> 16) & 0xFF;
  switch (message) {
    case WM_KEYDOWN:
    case WM_KEYUP:
    case WM_SYSKEYDOWN:
    case WM_SYSKEYUP:
      last_scan_code = 0;
      if (scan == 0 && wparam != 0) {
        const UINT mapped =
            MapVirtualKeyW(static_cast<UINT>(wparam), MAPVK_VK_TO_VSC_EX);
        if ((mapped & 0xFF) != 0) {
          last_scan_code = mapped & 0xFF;
          last_extended = (mapped & 0xFF00) == 0xE000 ||
                          IsExtendedKey(wparam) || ((lparam >> 24) & 1);
          lparam = WithScanCode(lparam, last_scan_code, last_extended);
        }
      }
      break;
    case WM_CHAR:
    case WM_SYSCHAR:
    case WM_DEADCHAR:
    case WM_SYSDEADCHAR:
      if (scan == 0 && last_scan_code != 0) {
        lparam = WithScanCode(lparam, last_scan_code, last_extended);
      }
      break;
    case WM_NCDESTROY:
      RemoveWindowSubclass(hwnd, FillScanCode, kSubclassId);
      break;
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}

}  // namespace

void InstallZeroScanCodeFix(HWND flutter_view) {
  if (flutter_view != nullptr) {
    SetWindowSubclass(flutter_view, FillScanCode, kSubclassId, 0);
  }
}
