/// Public legal URLs for Play Console and in-app links.
/// Override at build time: `--dart-define=PRIVACY_POLICY_URL=https://...`
class AppLegalUrls {
  AppLegalUrls._();

  static const String privacyPolicy = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://app.bldtrack.ai/privacy-policy',
  );

  static const String termsOfService = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://app.bldtrack.ai/terms',
  );

  static const String accountDeletion = String.fromEnvironment(
    'ACCOUNT_DELETION_URL',
    defaultValue: 'https://app.bldtrack.ai/delete-account',
  );

  static const String supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'privacy@bldtrack.ai',
  );
}