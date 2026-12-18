import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import 'supabase_service.dart';

/// Tokens returned after a native Google Sign-In authentication flow.
class GoogleAuthTokens {
  const GoogleAuthTokens({required this.idToken, this.accessToken});

  final String idToken;
  final String? accessToken;
}

/// Abstraction over the native Google Sign-In client for testability.
abstract class GoogleSignInProvider {
  /// Authenticates the user interactively and returns an ID token, or `null`
  /// if the user cancels.
  Future<GoogleAuthTokens?> authenticate({required String serverClientId});

  /// Signs out of any cached Google session.
  Future<void> signOut();
}

class _DefaultGoogleSignInProvider implements GoogleSignInProvider {
  static Future<void>? _initFuture;
  static String? _initializedServerClientId;

  Future<void> _ensureInitialized(String serverClientId) async {
    if (_initFuture == null) {
      _initializedServerClientId = serverClientId;
      _initFuture = GoogleSignIn.instance.initialize(
        serverClientId: serverClientId,
      );
    } else if (_initializedServerClientId != serverClientId) {
      throw const AuthActionException(
        'Google Sign-In was already initialized with a different client configuration.',
      );
    }

    try {
      await _initFuture;
    } catch (_) {
      _initFuture = null;
      _initializedServerClientId = null;
      rethrow;
    }
  }

  @override
  Future<GoogleAuthTokens?> authenticate({
    required String serverClientId,
  }) async {
    await _ensureInitialized(serverClientId);

    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const AuthActionException(
        'Google Sign-In is not supported on this platform.',
      );
    }

    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken?.trim();
    if (idToken == null || idToken.isEmpty) {
      throw const AuthActionException(
        'Google did not return an ID token. Please verify your Web OAuth Client ID configuration.',
      );
    }
    return GoogleAuthTokens(idToken: idToken);
  }

  @override
  Future<void> signOut() async {
    if (_initFuture == null) return;
    try {
      await _initFuture;
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Ignore Google SDK sign-out errors so Supabase sign-out completes cleanly.
    }
  }
}

/// User-facing exception thrown by [AuthService] on authentication failures.
class AuthActionException implements Exception {
  const AuthActionException(
    this.message, {
    this.isEmailNotConfirmed = false,
  });

  final String message;
  final bool isEmailNotConfirmed;

  @override
  String toString() => message;
}

/// Result returned after registering a new account with email and password.
class SignUpOutcome {
  const SignUpOutcome({
    required this.email,
    required this.requiresEmailVerification,
    this.user,
    this.session,
  });

  final String email;
  final bool requiresEmailVerification;
  final User? user;
  final Session? session;
}

/// Wrapper around [SupabaseService.client.auth] for email/password, native
/// Google ID-token authentication, session restoration, auth state observation,
/// and sign-out.
class AuthService {
  AuthService({
    SupabaseClient? client,
    GoogleSignInProvider? googleSignInProvider,
    String? googleWebClientId,
    void Function(String message)? logger,
  })  : _clientOverride = client,
        _googleProvider =
            googleSignInProvider ?? _DefaultGoogleSignInProvider(),
        _googleWebClientIdOverride = googleWebClientId,
        _log = logger ?? _defaultLogger;

  final SupabaseClient? _clientOverride;
  final GoogleSignInProvider _googleProvider;
  final String? _googleWebClientIdOverride;
  final void Function(String message) _log;

  static void _defaultLogger(String message) => debugPrint(message);

  String get _googleWebClientId => EnvConfig.normalizeGoogleClientId(
    _googleWebClientIdOverride ?? EnvConfig.googleWebClientId,
  );

  /// Whether a valid Web OAuth Client ID (`GOOGLE_WEB_CLIENT_ID`) required for
  /// native Android Google Sign-In ID tokens is configured.
  bool get isGoogleOAuthConfigured =>
      EnvConfig.isValidGoogleClientId(_googleWebClientId);

  SupabaseClient? get _clientOrNull {
    if (_clientOverride != null) {
      return _clientOverride;
    }
    if (SupabaseService.isInitialized) {
      return SupabaseService.client;
    }
    return null;
  }

  SupabaseClient _requireClient() {
    final client = _clientOrNull;
    if (client == null) {
      throw const AuthActionException(
        'Authentication service is unavailable because Supabase is not initialized.',
      );
    }
    return client;
  }

  /// Currently restored or active authenticated user, or null for guests.
  User? get currentUser => _clientOrNull?.auth.currentUser;

  /// Currently restored or active Supabase session, or null for guests.
  Session? get currentSession => _clientOrNull?.auth.currentSession;

  /// Stream of Supabase authentication state transitions.
  Stream<AuthState> get onAuthStateChange =>
      _clientOrNull?.auth.onAuthStateChange ?? const Stream<AuthState>.empty();

  /// Signs in an existing user with email and password via Supabase Auth.
  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final client = _requireClient();
    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user == null && response.session == null) {
        throw const AuthActionException(
          'Unable to sign in. Please check your credentials and try again.',
        );
      }
      return response;
    } on AuthActionException {
      rethrow;
    } on AuthException catch (error) {
      throw _toActionException(error);
    } catch (_) {
      throw const AuthActionException(
        'Unable to sign in right now. Please check your connection and try again.',
      );
    }
  }

  /// Registers a new account with email, password, and profile metadata.
  Future<SignUpOutcome> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
    required String state,
    required String district,
    String? villageOrCity,
  }) async {
    final client = _requireClient();
    final trimmedEmail = email.trim();
    final trimmedVillage = villageOrCity?.trim();

    try {
      final response = await client.auth.signUp(
        email: trimmedEmail,
        password: password,
        emailRedirectTo: 'com.aquavision.aquavision://login-callback/',
        data: <String, dynamic>{
          'full_name': fullName.trim(),
          'state': state,
          'district': district,
          if (trimmedVillage != null && trimmedVillage.isNotEmpty)
            'village_or_city': trimmedVillage,
        },
      );

      final user = response.user;
      final session = response.session;
      if (user == null) {
        throw const AuthActionException(
          'Registration could not be completed. Please try again.',
        );
      }

      // Supabase returns an empty identities list when an existing verified
      // email signs up again while email enumeration protection is enabled.
      final identities = user.identities;
      if (session == null && identities != null && identities.isEmpty) {
        throw const AuthActionException(
          'An account with this email already exists. Please sign in instead.',
        );
      }

      return SignUpOutcome(
        email: trimmedEmail,
        requiresEmailVerification: session == null,
        user: user,
        session: session,
      );
    } on AuthActionException {
      rethrow;
    } on AuthException catch (error) {
      throw _toActionException(error);
    } catch (_) {
      throw const AuthActionException(
        'Unable to create account right now. Please check your connection and try again.',
      );
    }
  }

  /// Resends the signup email verification link for an unverified account.
  Future<void> resendSignupVerification(String email) async {
    final client = _requireClient();
    try {
      await client.auth.resend(
  type: OtpType.signup,
  email: email.trim(),
  emailRedirectTo: 'com.aquavision.aquavision://login-callback/',
);
    } on AuthException catch (error) {
      throw _toActionException(error);
    } catch (_) {
      throw const AuthActionException(
        'Unable to resend verification email right now. Please try again.',
      );
    }
  }

  /// Sends a password reset email via Supabase Auth.
  Future<void> sendPasswordReset(String email) async {
    final client = _requireClient();
    try {
      await client.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (error) {
      throw _toActionException(error);
    } catch (_) {
      throw const AuthActionException(
        'Unable to send password reset email right now. Please try again.',
      );
    }
  }

  /// Signs in or registers a user via native Google Sign-In and Supabase
  /// `signInWithIdToken`.
  ///
  /// Returns `null` if the user cancels the Google sign-in sheet, or the
  /// resulting [AuthResponse] on success.
  Future<AuthResponse?> signInWithGoogle() async {
    final serverClientId = _googleWebClientId;
    if (serverClientId.isEmpty) {
      throw const AuthActionException(
        'Google Sign-In is not configured yet. Add GOOGLE_WEB_CLIENT_ID to .env and rebuild the app.',
      );
    }
    if (!EnvConfig.isValidGoogleClientId(serverClientId)) {
      _log(
        '[AuthService][GoogleCredentialManager] Invalid GOOGLE_WEB_CLIENT_ID format.',
      );
      throw const AuthActionException(
        'Invalid GOOGLE_WEB_CLIENT_ID format. Use your Web OAuth Client ID ending in .apps.googleusercontent.com without http:// or trailing slashes.',
      );
    }

    final client = _requireClient();

    final GoogleAuthTokens? tokens;
    try {
      tokens = await _googleProvider.authenticate(
        serverClientId: serverClientId,
      );
    } on GoogleSignInException catch (error) {
      _log(
        '[AuthService][GoogleCredentialManager] GoogleSignInException '
        'code=${error.code.name} description=${error.description ?? ''} '
        'details=${error.details ?? ''}',
      );
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      throw AuthActionException(_mapGoogleSignInError(error));
    } on PlatformException catch (error) {
      _log(
        '[AuthService][GoogleCredentialManager] PlatformException '
        'code=${error.code} message=${error.message ?? ''} '
        'details=${error.details ?? ''}',
      );
      final detail = (error.message ?? '').trim();
      throw AuthActionException(
        detail.isNotEmpty
            ? 'Google Credential Manager failed (${error.code}): $detail'
            : 'Google Credential Manager failed (${error.code}). Verify Google Play Services and OAuth configuration.',
      );
    } on AuthActionException catch (error) {
      _log(
        '[AuthService][GoogleCredentialManager] AuthActionException: ${error.message}',
      );
      rethrow;
    } catch (error) {
      _log(
        '[AuthService][GoogleCredentialManager] Unexpected error (${error.runtimeType}): $error',
      );
      throw const AuthActionException(
        'Google Credential Manager failed unexpectedly. Please check your connection and try again.',
      );
    }

    if (tokens == null) {
      return null;
    }

    try {
      _log(
        '[AuthService][Supabase] Exchanging Google ID token via signInWithIdToken.',
      );
      final response = await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: tokens.idToken,
        accessToken: tokens.accessToken,
      );
      if (response.user == null && response.session == null) {
        throw const AuthActionException(
          'Supabase Google sign-in failed: no session was returned.',
        );
      }
      return response;
    } on AuthActionException catch (error) {
      _log('[AuthService][Supabase] AuthActionException: ${error.message}');
      rethrow;
    } on AuthException catch (error) {
      _log(
        '[AuthService][Supabase] AuthException '
        'code=${error.code ?? ''} statusCode=${error.statusCode ?? ''} '
        'message=${error.message}',
      );
      final mapped = _toActionException(error);
      throw AuthActionException(
        'Supabase Google sign-in failed: ${mapped.message}',
        isEmailNotConfirmed: mapped.isEmailNotConfirmed,
      );
    } catch (error) {
      _log(
        '[AuthService][Supabase] Unexpected signInWithIdToken error (${error.runtimeType}): $error',
      );
      throw const AuthActionException(
        'Supabase Google sign-in failed. Please check your connection and try again.',
      );
    }
  }

  /// Signs out the current Supabase session and returns to guest state.
  Future<void> signOut() async {
    final client = _requireClient();
    try {
      await client.auth.signOut();
      await _googleProvider.signOut();
    } on AuthException catch (error) {
      throw _toActionException(error);
    } catch (_) {
      throw const AuthActionException(
        'Unable to sign out right now. Please try again.',
      );
    }
  }

  /// Maps an error delivered on the auth-state stream (for example from an
  /// expired or invalid deep-link callback) to a safe, user-facing message.
  ///
  /// Raw server messages and URL parameters are never surfaced or logged here.
  String friendlyCallbackError(Object error) {
    if (error is AuthActionException) {
      return error.message;
    }
    if (error is AuthException) {
      final lower = error.message.trim().toLowerCase();
      final code = (error.code ?? '').trim().toLowerCase();
      if (code == 'otp_expired' ||
          code == 'invalid_grant' ||
          lower.contains('expired')) {
        return 'This verification link has expired. Please request a new verification email and try again.';
      }
      if (lower.contains('code verifier') ||
          lower.contains('different device')) {
        return 'This verification link could not be completed on this device. Open the link on the same device where you created your account, or request a new verification email.';
      }
      if (code == 'access_denied' ||
          lower.contains('invalid') ||
          lower.contains('no code detected') ||
          lower.contains('flow state')) {
        return 'This verification link is invalid or has already been used. Please sign in, or request a new verification email if needed.';
      }
    }
    return 'Unable to complete email verification. Please try again or request a new verification email.';
  }

  static AuthActionException _toActionException(AuthException error) {
    final lower = error.message.trim().toLowerCase();
    final isUnconfirmed =
        error.code == 'email_not_confirmed' ||
        lower.contains('email not confirmed');
    return AuthActionException(
      _mapAuthError(error.message),
      isEmailNotConfirmed: isUnconfirmed,
    );
  }

  static String _mapAuthError(String rawMessage) {
    final lower = rawMessage.trim().toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please verify your email address before signing in. Check your inbox for the verification link.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('already exists')) {
      return 'An account with this email already exists. Please sign in instead.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (lower.contains('password')) {
      return rawMessage.trim();
    }
    if (lower.isEmpty) {
      return 'Authentication failed. Please try again.';
    }
    return rawMessage.trim();
  }

  static String _mapGoogleSignInError(GoogleSignInException error) {
    final detail = (error.description ?? '').trim();
    final suffix = detail.isNotEmpty ? ' ($detail)' : '';
    return switch (error.code) {
      GoogleSignInExceptionCode.clientConfigurationError =>
        'Google Credential Manager configuration error [${error.code.name}]$suffix. Verify your Android package name, SHA-1, and GOOGLE_WEB_CLIENT_ID.',
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google Credential Manager provider error [${error.code.name}]$suffix. Verify Google Play Services and OAuth client configuration.',
      GoogleSignInExceptionCode.uiUnavailable =>
        'Google Sign-In UI is unavailable [${error.code.name}]$suffix. Please try again.',
      GoogleSignInExceptionCode.interrupted =>
        'Google Sign-In was interrupted [${error.code.name}]$suffix. Please try again.',
      GoogleSignInExceptionCode.canceled => 'Google sign-in was cancelled.',
      GoogleSignInExceptionCode.userMismatch =>
        'Selected Google account mismatch [${error.code.name}]$suffix. Please try again.',
      GoogleSignInExceptionCode.unknownError =>
        'Google Credential Manager failed [${error.code.name}]$suffix. Verify your Web OAuth Client ID and Android SHA-1.',
    };
  }
}
