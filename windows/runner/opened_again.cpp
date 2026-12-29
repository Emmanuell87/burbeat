// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#include "opened_again.h"

#include <cwchar>
#include <initializer_list>

namespace {

constexpr wchar_t kName[] = L"Burbeat.Open";

UINT OpenedMessage() {
  static const UINT message = ::RegisterWindowMessageW(kName);
  return message;
}

BOOL CALLBACK FindMarked(HWND window, LPARAM found) {
  if (::GetPropW(window, kName) == nullptr) return TRUE;
  *reinterpret_cast<HWND*>(found) = window;
  return FALSE;
}

// The taskbar (of any screen), or the previews over it.
bool MouseOverTaskbar() {
  POINT at;
  if (!::GetCursorPos(&at)) return false;
  HWND under = ::GetAncestor(::WindowFromPoint(at), GA_ROOT);
  wchar_t name[64] = L"";
  if (under == nullptr || ::GetClassNameW(under, name, 64) == 0) return false;
  for (const wchar_t* taskbar :
       {L"Shell_TrayWnd", L"Shell_SecondaryTrayWnd", L"TaskListThumbnailWnd",
        L"XamlExplorerHostIslandWindow"}) {
    if (std::wcscmp(name, taskbar) == 0) return true;
  }
  return false;
}

}  // namespace

bool HandOverToOpenApp() {
#ifdef NDEBUG
  // Never closed: Windows does it when the process ends.
  ::CreateMutexW(nullptr, FALSE, L"Local\\Burbeat.Open");
  if (::GetLastError() != ERROR_ALREADY_EXISTS) return false;
  // It may be starting still, or closing: then this one goes on.
  for (int i = 0; i < 20; i++) {
    HWND window = nullptr;
    ::EnumWindows(FindMarked, reinterpret_cast<LPARAM>(&window));
    if (window != nullptr) {
      DWORD process = 0;
      ::GetWindowThreadProcessId(window, &process);
      ::AllowSetForegroundWindow(process);
      DWORD_PTR answer = 0;
      return ::SendMessageTimeoutW(window, OpenedMessage(), 0, 0,
                                   SMTO_ABORTIFHUNG, 3000, &answer) != 0;
    }
    ::Sleep(100);
  }
#endif
  return false;
}

void MarkAsOpenApp(HWND window) {
#ifdef NDEBUG
  ::SetPropW(window, kName, reinterpret_cast<HANDLE>(1));
#endif
}

const char* OpenedAgain(HWND window, UINT message, WPARAM wparam) {
  if (message == OpenedMessage()) {
    if (::IsIconic(window)) ::ShowWindow(window, SW_RESTORE);
    ::SetForegroundWindow(window);
    return "another launch";
  }
  if (MinimizesBubble(window, message, wparam)) return "taskbar, active";
  // One press brings several of these, and not always the first.
  const bool active =
      (message == WM_ACTIVATE && LOWORD(wparam) != WA_INACTIVE) ||
      ((message == WM_ACTIVATEAPP || message == WM_NCACTIVATE) &&
       wparam != FALSE) ||
      message == WM_SETFOCUS;
  if (!active || !MouseOverTaskbar()) return nullptr;
  static ULONGLONG last = 0;
  const ULONGLONG now = ::GetTickCount64();
  const bool same = now - last < 250;
  last = now;
  if (same) return nullptr;
  switch (message) {
    case WM_ACTIVATEAPP:
      return "taskbar, app";
    case WM_NCACTIVATE:
      return "taskbar, frame";
    case WM_SETFOCUS:
      return "taskbar, focus";
    default:
      return "taskbar";
  }
}

bool MinimizesBubble(HWND window, UINT message, WPARAM wparam) {
  if (message != WM_SYSCOMMAND || (wparam & 0xFFF0) != SC_MINIMIZE) {
    return false;
  }
  // The bubble is the only time it's a popup (window_frame.dart).
  return (::GetWindowLongPtrW(window, GWL_STYLE) & WS_POPUP) != 0;
}
