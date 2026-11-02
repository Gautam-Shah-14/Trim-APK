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

  static const String operatorLine =
      'Gautam Shah (sole proprietor), trading as Trim by TokenBurners';
  static const String contactEmail = 'connect@tokenburners.co.in';
  static const String tokenBurnersUrl = 'https://tokenburners.co.in';

  static const int holdMinutes = 5;
  static const int cancelCutoffHours = 2;

  static String legalUrl(String slug) => '$websiteUrl/$slug';
}

class LegalLink {
  final String title;
  final String slug;
  const LegalLink(this.title, this.slug);
  String get url => AppConfig.legalUrl(slug);
}

const legalLinks = <LegalLink>[
  LegalLink('Terms of Service', 'terms'),
  LegalLink('Privacy Policy', 'privacy'),
  LegalLink('Refund & Cancellation', 'refund-cancellation'),
  LegalLink('Payments disclaimer', 'payments-disclaimer'),
  LegalLink('AI suggestion disclaimer', 'ai-disclaimer'),
  LegalLink('Review policy', 'review-policy'),
  LegalLink('Cookies', 'cookies'),
];
