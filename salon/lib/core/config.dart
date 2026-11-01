/// Non-secret build-time configuration (`--dart-define`). No secrets live in this app.
class AppConfig {
  static const apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000/v1');
  static const useMock = bool.fromEnvironment('USE_MOCK', defaultValue: false);
  static const websiteUrl =
      String.fromEnvironment('WEBSITE_URL', defaultValue: 'https://trim.tokenburners.co.in');
  static const maxImageBytes = 200 * 1024;
}
