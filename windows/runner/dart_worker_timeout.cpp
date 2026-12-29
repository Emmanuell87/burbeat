// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

#include "dart_worker_timeout.h"

#ifdef _DEBUG

#include <windows.h>
#include <dbghelp.h>

#include <cstdio>
#include <string>

void KeepDartWorkersAlive() {
  HMODULE engine = ::GetModuleHandleW(L"flutter_windows.dll");
  wchar_t dll_path[MAX_PATH];
  if (engine == nullptr ||
      ::GetModuleFileNameW(engine, dll_path, MAX_PATH) == 0) {
    return;
  }
  std::wstring dir(dll_path);
  dir = dir.substr(0, dir.find_last_of(L"\\/"));

  HANDLE process = ::GetCurrentProcess();
  ::SymSetOptions(SYMOPT_UNDNAME | SYMOPT_FAIL_CRITICAL_ERRORS);
  if (!::SymInitializeW(process, dir.c_str(), FALSE)) return;
  ::SymLoadModuleExW(process, nullptr, dll_path, nullptr,
                     reinterpret_cast<DWORD64>(engine), 0, nullptr, 0);

  char buffer[sizeof(SYMBOL_INFO) + MAX_SYM_NAME];
  auto* symbol = reinterpret_cast<SYMBOL_INFO*>(buffer);
  symbol->SizeOfStruct = sizeof(SYMBOL_INFO);
  symbol->MaxNameLen = MAX_SYM_NAME;
  if (::SymFromName(process, "dart::FLAG_worker_timeout_millis", symbol) &&
      symbol->Size == sizeof(int)) {
    auto* timeout = reinterpret_cast<int*>(symbol->Address);
    const int before = *timeout;
    *timeout = 24 * 60 * 60 * 1000;  // a day
    printf("[Runner] Dart worker timeout %d ms -> %d ms (dart-lang/sdk#65118)\n",
           before, *timeout);
  } else {
    printf("[Runner] Dart worker timeout not changed: no engine symbols\n");
  }
  fflush(stdout);
  ::SymCleanup(process);
}

#else

void KeepDartWorkersAlive() {}

#endif
