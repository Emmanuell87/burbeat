// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/logging.dart';

const _channel = MethodChannel('burbeat/device');

/// What this device says about itself to the other side of the shared
/// library: its model (a phone) or name (the PC), system and app version.
typedef DeviceInfo = ({String? model, String? os, String? app});

DeviceInfo? _cached;

/// This device's [DeviceInfo] (read once).
Future<DeviceInfo> deviceInfo() async {
  if (_cached case final c?) return c;
  String? model;
  String? os;
  String? app;
  try {
    if (Platform.isAndroid) {
      final m = await _channel.invokeMapMethod<String, Object?>('info');
      model = modelName(m?['maker'] as String?, m?['model'] as String?);
      final v = m?['android'] as String?;
      os = v == null ? 'Android' : 'Android $v';
    } else {
      model = Platform.localHostname;
      os = systemName(
        Platform.operatingSystem,
        Platform.operatingSystemVersion,
      );
    }
  } catch (e) {
    logW('[Device] $e');
  }
  try {
    final p = await PackageInfo.fromPlatform();
    app = 'Burbeat ${p.version}';
  } catch (e) {
    logW('[Device] version: $e');
  }
  return _cached = (model: model, os: os, app: app);
}

/// "Samsung SM-A546E" ("Google Pixel 8": the maker isn't repeated).
String? modelName(String? maker, String? model) {
  if (model == null || model.isEmpty) return null;
  if (maker == null || maker.isEmpty) return model;
  final m = maker[0].toUpperCase() + maker.substring(1);
  return model.toLowerCase().startsWith(maker.toLowerCase())
      ? model
      : '$m $model';
}

/// "Windows 11 Pro" from Windows' '"Windows 11 Pro" 10.0 (Build 26300)'.
String systemName(String os, String version) {
  final quoted = RegExp(r'"([^"]+)"').firstMatch(version);
  if (quoted != null) {
    final name = quoted.group(1)!;
    // Windows 11 still calls itself "Windows 10" there; its build tells.
    final build = int.tryParse(
      RegExp(r'Build (\d+)').firstMatch(version)?.group(1) ?? '',
    );
    if (build != null && build >= 22000 && name.startsWith('Windows 10')) {
      return name.replaceFirst('Windows 10', 'Windows 11');
    }
    return name;
  }
  return os.isEmpty ? version : os[0].toUpperCase() + os.substring(1);
}
