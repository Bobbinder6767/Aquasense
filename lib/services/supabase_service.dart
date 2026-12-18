import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';

/// Singleton service managing Supabase initialization and client access.
class SupabaseService {
  SupabaseService._();

  static bool _initialized = false;

  /// Initializes the Supabase client using environment variables from [EnvConfig].
  static Future<void> initialize() async {
    if (_initialized) return;
    EnvConfig.validate();
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      anonKey: EnvConfig.supabasePublishableKey,
    );
    _initialized = true;
  }

  /// Whether [initialize] has completed successfully.
  static bool get isInitialized => _initialized;

  /// Active [SupabaseClient] instance.
  static SupabaseClient get client => Supabase.instance.client;
}
