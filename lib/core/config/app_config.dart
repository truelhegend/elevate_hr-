import 'package:flutter/foundation.dart' show kIsWeb;

/// Runtime configuration.
///
/// Supabase credentials are supplied at build/run time:
///
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
///
/// The anon key is safe to ship in a client binary: every request is still
/// constrained by row level security. Never put the service-role key here.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  /// Google Sign-In is native-only.
  static bool get googleSignInSupported => !kIsWeb && googleWebClientId.isNotEmpty;
}
