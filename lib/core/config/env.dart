import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized environment and application mode configuration.
///
/// Credentials are read from `.env` at startup and must never be logged
/// or embedded in source code.
class EnvConfig {
  EnvConfig._();

  /// Centralized default demonstration mode toggle.
  ///
  /// Defaults to `false` so AquaSense queries real historical observations
  /// (`is_demo = false`). Demo mode remains available as an explicit fallback
  /// via Settings and never mixes demo and real records.
  static const bool isDemoMode = false;

  /// Supabase project URL from `.env`.
  static String get supabaseUrl => _readEnv('SUPABASE_URL');

  /// Supabase publishable / anon key from `.env`.
  ///
  /// Checks `SUPABASE_PUBLISHABLE_KEY` first and falls back to
  /// `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` if present in `.env`.
  static String get supabasePublishableKey {
    final primary = _readEnv('SUPABASE_PUBLISHABLE_KEY');
    if (primary.isNotEmpty) {
      return primary;
    }
    return _readEnv('NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY');
  }

  /// Google Cloud Web Application OAuth Client ID from `.env`.
  ///
  /// Used as `serverClientId` during native Google Sign-In so Android
  /// Credential Manager returns an ID token accepted by Supabase
  /// `signInWithIdToken`. Client secrets must never be placed in Flutter code.
  static String get googleWebClientId =>
      normalizeGoogleClientId(_readEnv('GOOGLE_WEB_CLIENT_ID'));

  /// Normalizes a Google OAuth Client ID by stripping accidental surrounding
  /// quotes, URL scheme (`http://` / `https://`), and trailing slashes.
  static String normalizeGoogleClientId(String raw) {
    var value = raw.trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1).trim();
    }
    value = value.replaceFirst(
      RegExp(r'^https?://', caseSensitive: false),
      '',
    );
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.trim();
  }

  /// Returns whether [value] looks like a valid Google OAuth Client ID
  /// (`<client>.apps.googleusercontent.com`) and not a URL or Client Secret.
  static bool isValidGoogleClientId(String value) {
    if (value.isEmpty ||
        value.contains('://') ||
        value.contains('/') ||
        RegExp(r'\s').hasMatch(value)) {
      return false;
    }
    return value.endsWith('.apps.googleusercontent.com');
  }

  /// Validates that required environment variables are loaded and non-empty.
  static void validate() {
    if (supabaseUrl.isEmpty) {
      throw StateError(
        'Missing SUPABASE_URL in .env configuration.',
      );
    }
    if (supabasePublishableKey.isEmpty) {
      throw StateError(
        'Missing SUPABASE_PUBLISHABLE_KEY in .env configuration.',
      );
    }
  }

  static String _readEnv(String key) {
    if (!dotenv.isInitialized) {
      return '';
    }
    return (dotenv.env[key] ?? '').trim();
  }
}
