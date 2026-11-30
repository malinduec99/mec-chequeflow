class AppConfig {
  static const String edition = String.fromEnvironment(
    'EDITION',
    defaultValue: 'free',
  );

  /// Unlocked dynamically in real time when Super Admin activates Pro
  static bool runtimeProUnlocked = false;

  static bool get isPro =>
      edition.toLowerCase() == 'pro' || runtimeProUnlocked;

  static String get appTitle => isPro ? 'MEC ChequeFlow Pro' : 'ChequeFlow';
  static String get editionBadge =>
      isPro ? 'PRO • ACTIVATED' : 'FREE • UNIVERSAL EDITION';

  // Clear feature limits for Free vs Pro
  static int get maxBankAccounts => isPro ? 9999 : 2;
  static int get maxActiveCheques => isPro ? 9999 : 50;
  static bool get allowMecposSync => isPro;
  static bool get allowOverdraftRadar => isPro;
  static bool get allowCsvExport => isPro;
  static bool get allowBounceAutoReversal => isPro;
}
