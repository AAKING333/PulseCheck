/// Runtime configuration for the PulseCheck mobile client.
///
/// Override the API base URL at build/run time:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:5000/api/v1
abstract final class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000/api/v1',
  );

  static const Duration requestTimeout = Duration(seconds: 15);
}
