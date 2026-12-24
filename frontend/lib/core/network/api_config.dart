/// Backend configuration resolved from `--dart-define=API_BASE_URL=...`.
///
/// Examples:
/// - Android emulator: `--dart-define=API_BASE_URL=http://10.0.2.2:8080`
/// - Web / Desktop / iOS simulator: `--dart-define=API_BASE_URL=http://localhost:8080`
/// - Physical device (LAN): `--dart-define=API_BASE_URL=http://192.168.1.10:8080`
///
/// When empty (default), the app runs in offline Demo Mode.
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get normalizedBaseUrl {
    final trimmed = baseUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool get isConfigured => normalizedBaseUrl.isNotEmpty;

  static Uri wsUri(String token) {
    final httpUri = Uri.parse(normalizedBaseUrl);
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return httpUri.replace(
      scheme: wsScheme,
      path: '${httpUri.path}/ws',
      queryParameters: {'token': token},
    );
  }
}
