// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../database/settings_service.dart';
import '../platform/local_server.dart';

/// The HTTP client for the servers: where the music comes from, and the PC
/// the library is shared with (one or two, see [SettingsService.pcUrl]).
/// Each gets its own key, and only that one; covers, lyrics and other sites
/// get none. The PC itself has no key and needs none. While the server that
/// comes with the app starts, requests to it wait.
class ApiClient extends http.BaseClient {
  ApiClient(this._settings, [http.Client? inner])
    : _inner = inner ?? http.Client();

  final SettingsService? _settings;
  final http.Client _inner;

  /// Whether [url] is the server's (same scheme, host and port).
  static bool isServer(Uri url, String api) {
    final server = Uri.tryParse(api);
    return server != null &&
        url.scheme == server.scheme &&
        url.host == server.host &&
        url.port == server.port;
  }

  /// The key to send to [url]: the app's own server's, or the one from
  /// pairing with the PC. Null: it's neither, or asks for none.
  static String? keyFor(SettingsService? settings, Uri url) {
    final api = settings?.apiUrl ?? AppConfig.apiUrl;
    if (isServer(url, api)) {
      if (LocalServer.instance.keyFor(api) case final own?) return own;
    }
    final pc = settings?.pcUrl;
    return pc != null && isServer(url, pc) ? settings?.syncKey : null;
  }

  /// [url] with the key in it, for the player (it can't send headers).
  static String withKey(String url, String? key) {
    if (key == null) return url;
    final uri = Uri.parse(url);
    return uri
        .replace(queryParameters: {...uri.queryParameters, 'key': key})
        .toString();
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final settings = _settings;
    if (LocalServer.instance.starting case final starting?
        when isServer(request.url, settings?.apiUrl ?? AppConfig.apiUrl)) {
      await starting;
    }
    final key = keyFor(settings, request.url);
    if (key != null && !request.headers.containsKey('authorization')) {
      request.headers['authorization'] = 'Bearer $key';
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
