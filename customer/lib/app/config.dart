/// Build-time configuration. Only NON-SECRET values, supplied via --dart-define.
class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/v1',
  );
  static const bool useMock = bool.fromEnvironment('USE_MOCK');
  static const String websiteUrl = String.fromEnvironment(
    'WEBSITE_URL',
    defaultValue: 'https://trim.tokenburners.co.in',
  );

  static const String contactEmail = 'connect@tokenburners.co.in';
  static const String tokenBurnersUrl = 'https://tokenburners.co.in';

  static const int holdMinutes = 5;
  static const int cancelCutoffHours = 2;

  /// Legal pages are owned by TokenBurners; Trim links straight to them (one constant).
  static const String legalBase = 'https://tokenburners.co.in/legal';
  static const String privacyUrl = '$legalBase/privacy-policy';
  static const String termsUrl = '$legalBase/terms-of-use';
  static const String cookiesUrl = '$legalBase/cookies-notice';

  /// Short Trim product notices live on the Trim website.
  static String noticeUrl(String slug) => '$websiteUrl/legal/$slug';
}

class LegalLink {
  final String title;
  final String url;
  const LegalLink(this.title, this.url);
}

/// TokenBurners legal documents (open in the external browser).
const legalLinks = <LegalLink>[
  LegalLink('Privacy Policy', AppConfig.privacyUrl),
  LegalLink('Terms of Use', AppConfig.termsUrl),
  LegalLink('Cookies Notice', AppConfig.cookiesUrl),
];

/// Trim product notices.
final productNotices = <LegalLink>[
  LegalLink('AI suggestion notice', AppConfig.noticeUrl('ai-suggestions')),
  LegalLink('Payments notice', AppConfig.noticeUrl('payments')),
  LegalLink('Review guidelines', AppConfig.noticeUrl('reviews')),
  LegalLink('Refund & Cancellation', AppConfig.noticeUrl('refund-cancellation')),
];
