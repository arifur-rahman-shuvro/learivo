/// Backend configuration. Defaults point at the STAGING Supabase project.
/// The publishable key is public by design (it is protected by row-level security).
/// Production is selected only at release time with --dart-define.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://jnksqmxftjvxueharyhm.supabase.co',
  );
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_5RUNCi_mpSj6JggSRXN1RA_uc2OSGAk',
  );
  /// Crash reporting is off unless a DSN is passed with --dart-define=SENTRY_DSN=...
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const authRedirect = 'app.learivo://auth-callback';
}
