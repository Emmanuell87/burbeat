# Copyright (C) 2025-2026 Emmanuell87
# SPDX-License-Identifier: GPL-3.0-only

# Runs the app on Windows like `flutter run -d windows`, but keeps the flutter
# tool's connection to the app: its Dart VM keeps idle worker threads alive.
#
# Dart SDK bug dart-lang/sdk#65118 (fixed in Dart after 3.14): on Windows a
# worker thread that retires after --worker_timeout_millis (5 s) cancels the
# socket read it posted, which reads as the connection closing ("Lost
# connection to device"). flutter.bat can't pass that flag to its own Dart, so
# this starts the tool as flutter.bat does, with it. The app's side is in
# windows/runner/dart_worker_timeout.cpp. Remove both once Flutter ships a Dart
# with the fix.
#
# Usage, from anywhere: .\tool\run_windows.ps1 [more flutter run options]

$flutter = (Get-Command flutter -ErrorAction Stop).Source
$root = Split-Path (Split-Path $flutter)
$dart = Join-Path $root 'bin\cache\dart-sdk\bin\dart.exe'
$tools = Join-Path $root 'packages\flutter_tools\.dart_tool\package_config.json'
$snapshot = Join-Path $root 'bin\cache\flutter_tools.snapshot'
foreach ($file in $dart, $tools, $snapshot) {
    if (-not (Test-Path $file)) {
        Write-Error "Not found: $file. Run any flutter command once, then try again."
        exit 1
    }
}

$env:FLUTTER_ROOT = $root
Push-Location (Split-Path $PSScriptRoot)
try {
    & $dart --worker_timeout_millis=86400000 "--packages=$tools" $snapshot run -d windows @args
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
