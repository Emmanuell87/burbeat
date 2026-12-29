// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Debug helpers for hot restart; see lib/features/player/data/audio/mpv_hot_restart_guard.dart.

#include "mpv_hot_restart.h"

#include <windows.h>

#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <string>

namespace {

// Must match media_kit's NativeReferenceHolder (1.2.x).
constexpr int kReferenceBufferSize = 512;

using SetWakeupCallback = void (*)(void* ctx, void (*cb)(void*), void* data);

// media_kit (in debug) keeps the live mpv handles in a buffer and saves its
// address in a temp file named after the process id, so the next isolate
// finds them after a hot restart. It never deletes those files.
constexpr wchar_t kReferenceFilePrefix[] =
    L"com.alexmercerind.media_kit.NativeReferenceHolder.";

std::wstring TempDirectory() {
  wchar_t temp[MAX_PATH + 1];
  const DWORD length = GetTempPathW(MAX_PATH + 1, temp);
  if (length == 0 || length > MAX_PATH) return L"";
  return temp;  // ends with a backslash
}

std::wstring ReferenceFilePath(DWORD pid) {
  const std::wstring temp = TempDirectory();
  if (temp.empty()) return L"";
  return temp + kReferenceFilePrefix + std::to_wstring(pid);
}

bool IsRunning(DWORD pid) {
  const HANDLE process =
      OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  // Access denied: it exists, it's just not ours.
  if (process == nullptr) return GetLastError() == ERROR_ACCESS_DENIED;
  DWORD code = 0;
  const bool running =
      GetExitCodeProcess(process, &code) && code == STILL_ACTIVE;
  CloseHandle(process);
  return running;
}

intptr_t* ReferenceBuffer() {
  const std::wstring path = ReferenceFilePath(GetCurrentProcessId());
  if (path.empty()) return nullptr;
  std::ifstream file(path);
  unsigned long long address = 0;
  if (!(file >> address) || address == 0) return nullptr;
  return reinterpret_cast<intptr_t*>(static_cast<uintptr_t>(address));
}

}  // namespace

void DeleteStaleMpvReferenceFiles() {
#ifdef _DEBUG
  const std::wstring temp = TempDirectory();
  if (temp.empty()) return;
  const DWORD own_pid = GetCurrentProcessId();
  WIN32_FIND_DATAW entry;
  const HANDLE find =
      FindFirstFileW((temp + kReferenceFilePrefix + L"*").c_str(), &entry);
  if (find == INVALID_HANDLE_VALUE) return;
  const size_t prefix_length = wcslen(kReferenceFilePrefix);
  do {
    const DWORD pid = static_cast<DWORD>(
        wcstoul(entry.cFileName + prefix_length, nullptr, 10));
    // Ours can only be left from an older process with the same id (no hot
    // restart happens before the process starts). Another running process
    // may be a second copy of the app, still using its file.
    if (pid != 0 && (pid == own_pid || !IsRunning(pid))) {
      DeleteFileW((temp + entry.cFileName).c_str());
    }
  } while (FindNextFileW(find, &entry));
  FindClose(find);
#endif
}

// Dart attaches this as a NativeFinalizer, so it runs while the old isolate
// shuts down (a hot restart or closing the app), before its wakeup callbacks
// are freed. It detaches those callbacks from every live libmpv player so
// none of them calls into the dead isolate (a playing player wakes up many
// times per second).
extern "C" __declspec(dllexport) void AppDetachMpvPlayers(void* /*token*/) {
  const HMODULE mpv = GetModuleHandleW(L"libmpv-2.dll");
  if (mpv == nullptr) return;
  const auto set_wakeup_callback = reinterpret_cast<SetWakeupCallback>(
      GetProcAddress(mpv, "mpv_set_wakeup_callback"));
  intptr_t* buffer = ReferenceBuffer();
  if (set_wakeup_callback == nullptr || buffer == nullptr) return;
  for (int i = 0; i < kReferenceBufferSize; i++) {
    if (buffer[i] != 0) {
      set_wakeup_callback(reinterpret_cast<void*>(buffer[i]), nullptr, nullptr);
    }
  }
}
