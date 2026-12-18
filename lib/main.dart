import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'aquasense_dashboard.dart';
import 'repositories/groundwater_repository.dart';
import 'screens/create_account_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/splash_screen.dart';
import 'services/auth_service.dart';
import 'services/onboarding_service.dart';
import 'services/supabase_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? startupError;
  try {
    await dotenv.load(fileName: '.env');
    await SupabaseService.initialize();
  } catch (error) {
    startupError =
        'Failed to initialize AquaSense configuration. Please verify .env settings.';
  }

  final onboardingCompleted = startupError == null
      ? (await OnboardingService.isCompleted() ||
          SupabaseService.client.auth.currentUser != null)
      : true;

  runApp(
    AquaSenseApp(
      startupError: startupError,
      onboardingCompleted: onboardingCompleted,
      showSplash: startupError == null,
    ),
  );
}

class AquaSenseApp extends StatefulWidget {
  const AquaSenseApp({
    super.key,
    this.startupError,
    this.onboardingCompleted = true,
    this.showSplash = false,
    this.dashboard,
    this.authService,
    this.repository,
  });

  final String? startupError;
  final bool onboardingCompleted;
  final bool showSplash;

  /// Optional dashboard override for widget testing.
  final Widget? dashboard;

  /// Optional auth service override for widget testing.
  final AuthService? authService;

  /// Optional groundwater repository override for widget testing.
  final GroundwaterRepository? repository;

  @override
  State<AquaSenseApp> createState() => _AquaSenseAppState();
}

class _AquaSenseAppState extends State<AquaSenseApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final AuthService _authService;
  StreamSubscription<AuthState>? _authSubscription;
  late bool _onboardingCompleted;
  late bool _splashCompleted;
  String? _pendingAuthErrorMessage;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    _splashCompleted = !widget.showSplash;
    // A deep-link callback can restore a session before the widget tree is
    // built. Treat any active session as completed onboarding so the user
    // lands on the dashboard instead of the onboarding screen.
    _onboardingCompleted =
        widget.onboardingCompleted || _authService.currentUser != null;
    _authSubscription = _authService.onAuthStateChange.listen(
      _handleAuthState,
      onError: (Object error, StackTrace stackTrace) {
        _showAuthError(_authService.friendlyCallbackError(error));
      },
    );
  }

  void _handleAuthState(AuthState authState) {
    if (!mounted) return;
    final hasSession =
        authState.session != null || _authService.currentUser != null;
    final isSignInEvent = authState.event == AuthChangeEvent.signedIn;

    if ((isSignInEvent || authState.event == AuthChangeEvent.initialSession) &&
        hasSession &&
        !_onboardingCompleted) {
      unawaited(OnboardingService.markCompleted());
      setState(() => _onboardingCompleted = true);
    }

    if (isSignInEvent && hasSession) {
      // Defer navigation until the root widget has rebuilt with the dashboard
      // (important when a verification link cold-starts the app).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });
    }
  }

  void _showAuthError(String message) {
    if (!mounted) return;
    final messenger = _scaffoldMessengerKey.currentState;
    if (messenger == null) {
      _pendingAuthErrorMessage = message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pending = _pendingAuthErrorMessage;
        if (pending == null) return;
        _pendingAuthErrorMessage = null;
        _scaffoldMessengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(pending)));
      });
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _completeOnboarding({Widget? followUpScreen}) async {
    await OnboardingService.markCompleted();
    if (!mounted) return;
    setState(() => _onboardingCompleted = true);
    if (followUpScreen != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _navigatorKey.currentState?.push(
          MaterialPageRoute<void>(builder: (_) => followUpScreen),
        );
      });
    }
  }

  void _completeSplash() {
    if (!mounted || _splashCompleted) return;
    setState(() => _splashCompleted = true);
  }

  Widget _buildLandingHome() {
    if (_onboardingCompleted) {
      return widget.dashboard ??
          AquaSenseDashboard(
            authService: _authService,
            repository: widget.repository,
          );
    }
    return OnboardingScreen(
      onGetStarted: () => _completeOnboarding(
        followUpScreen: CreateAccountScreen(
          authService: _authService,
          repository: widget.repository,
        ),
      ),
      onSignIn: () => _completeOnboarding(
        followUpScreen: SignInScreen(
          authService: _authService,
          repository: widget.repository,
        ),
      ),
      onContinueAsGuest: () => _completeOnboarding(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget homeContent;
    if (widget.startupError != null) {
      homeContent = _StartupErrorScreen(message: widget.startupError!);
    } else if (!_splashCompleted) {
      homeContent = AquaSenseSplashScreen(
        key: const ValueKey('splash'),
        onComplete: _completeSplash,
      );
    } else {
      homeContent = _buildLandingHome();
    }

    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'AquaSense',
      debugShowCheckedModeBanner: false,
      home: widget.showSplash
          ? AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              child: homeContent,
            )
          : homeContent,
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xfff4f8fb),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xffdce5ef)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.error_outline, color: Color(0xffba1a1a)),
                          SizedBox(width: 8),
                          Text(
                            'Initialization Error',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xff102a43),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        message,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xff505f76),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
