/// Supabase settings come from --dart-define, never from source control.
///
///   flutter run --dart-define=SUPABASE_URL=https://xyz.supabase.co \
///               --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
///
/// Use the same project and publishable key as the web app's
/// NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY.
library;

abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Where password-reset emails send people (the web app's callback).
  static const authRedirectUrl = String.fromEnvironment('AUTH_REDIRECT_URL');

  /// Where sign-up confirmation emails send people back to: the app itself
  /// (Android intent filter / iOS URL scheme). Must be in Supabase's
  /// Redirect URLs.
  static const appRedirectUrl = 'com.scraply.app://auth-callback';

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
