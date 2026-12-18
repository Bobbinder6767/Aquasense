import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized environment and application mode configuration.
///
/// Credentials are read from `.env` at startup and must never be logged
/// or embedded in source code.
class EnvConfig {
  EnvConfig._();

  /// Centralized demonstration mode toggle.
  ///
  /// Defaults to `false` so live non-demo records (`is_demo = false`) are
  /// queried unless `IS_DEMO_MODE=true` is explicitly configured in `.env`.
  /// Never mix demo and real records.
  static bool get isDemoMode {
    final raw = _readEnv('IS_DEMO_MODE').toLowerCase();
    return raw == 'true' || raw == '1';
  }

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
