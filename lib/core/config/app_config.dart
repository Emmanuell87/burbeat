class AppConfig {
  AppConfig._();

  /// The server's port: an unusual one, so no other program (Unreal and
  /// many dev tools take 8000) is ever in its way.
  static const int apiPort = 43817;

  /// The port the server used before; saved addresses with it move over.
  static const int oldApiPort = 8000;

  /// The server that comes with the app, on this same device.
  static const String ownUrl = 'http://127.0.0.1:$apiPort';

  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:$apiPort',
  );

  /// Whether Settings offers sharing the library with a PC. Not in the
  /// builds for other people: their PC's server only answers that PC.
  static const bool sharing = bool.fromEnvironment(
    'SHARED_LIBRARY',
    defaultValue: true,
  );

  /// Whether the app says when a new version is out. Only in the builds for
  /// other people: one made from the source is updated from the source.
  static const bool newVersions = bool.fromEnvironment('NEW_VERSIONS');

  /// The server's address from what was typed: an address alone
  /// ("192.168.1.20") gets the rest. Null: it isn't one.
  static String? serverUrl(String typed) {
    final text = typed.trim();
    final uri = Uri.tryParse(text.contains('://') ? text : 'http://$text');
    if (uri == null || !const {'http', 'https'}.contains(uri.scheme)) {
      return null;
    }
    if (!RegExp(r'^[A-Za-z0-9.:-]+$').hasMatch(uri.host)) return null;
    final port = uri.hasPort || uri.scheme == 'https' ? null : apiPort;
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: port ?? (uri.hasPort ? uri.port : null),
    ).toString();
  }
}
