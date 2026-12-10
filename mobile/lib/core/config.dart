/// Runtime configuration for the PulseCheck mobile client.
///
/// Override the default API base URL at build/run time:
///   flutter run --dart-define=API_BASE_URL=https://your-api.example.com/api/v1
///
/// The app can also override this at runtime via a saved Server URL setting.
abstract final class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000/api/v1',
  );

  static const Duration requestTimeout = Duration(seconds: 15);

  static String normalizeApiBaseUrl(String input) {
    var value = input.trim();
    if (value.isEmpty) {
      throw const FormatException('Server URL is required.');
    }
    if (!value.contains('://')) {
      value = 'https://$value';
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException('Enter a valid server URL.');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw const FormatException('Server URL must start with http:// or https://');
    }

    var path = uri.path;
    if (path.isEmpty || path == '/') {
      path = '/api/v1';
    }
    // Trim trailing slash for consistency.
    if (path.endsWith('/') && path.length > 1) {
      path = path.substring(0, path.length - 1);
    }

    final normalized = Uri(
      scheme: scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    );
    return normalized.toString();
  }

  static String serverLabel(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }
}
