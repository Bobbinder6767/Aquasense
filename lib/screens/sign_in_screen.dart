import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../repositories/groundwater_repository.dart';
import '../services/auth_service.dart';
import '../widgets/aquasense_brand_widgets.dart';
import 'create_account_screen.dart';

/// Stitch-inspired Mobile Sign In screen connected to Supabase Auth.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.authService,
    this.repository,
    this.initialEmail,
    this.onAuthenticated,
    this.onCreateAccount,
    this.onContinueAsGuest,
    this.onSignInSubmit,
    this.onGoogleSignIn,
    this.onForgotPassword,
  });

  final AuthService? authService;
  final GroundwaterRepository? repository;
  final String? initialEmail;
  final VoidCallback? onAuthenticated;
  final VoidCallback? onCreateAccount;
  final VoidCallback? onContinueAsGuest;
  final void Function(String email, String password, bool rememberMe)?
      onSignInSubmit;
  final VoidCallback? onGoogleSignIn;
  final VoidCallback? onForgotPassword;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  static const String _rememberedEmailKey = 'aquasense_remembered_email';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  late final AuthService _authService;
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isSubmitting = false;
  bool _isGoogleSubmitting = false;
  bool _isResendingVerification = false;
  String? _unverifiedEmail;
  String? _statusMessage;
  AquaSenseStatusTone _statusTone = AquaSenseStatusTone.info;

  bool get _isBusy => _isSubmitting || _isGoogleSubmitting;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    final initialEmail = widget.initialEmail?.trim();
    if (initialEmail != null && initialEmail.isNotEmpty) {
      _emailController.text = initialEmail;
    }
    _loadRememberedEmail();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadRememberedEmail() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_rememberedEmailKey);
      if (!mounted || saved == null || saved.isEmpty) return;
      setState(() {
        if (_emailController.text.trim().isEmpty) {
          _emailController.text = saved;
        }
        _rememberMe = true;
      });
    } catch (_) {
      // Ignore storage failures.
    }
  }

  Future<void> _persistRememberedEmail(String email) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_rememberMe) {
        await prefs.setString(_rememberedEmailKey, email);
      } else {
        await prefs.remove(_rememberedEmailKey);
      }
    } catch (_) {
      // Ignore storage failures.
    }
  }

  void _completeAuthentication() {
    if (widget.onAuthenticated != null) {
      widget.onAuthenticated!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _handleSignIn() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (widget.onSignInSubmit != null) {
      widget.onSignInSubmit!(email, password, _rememberMe);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _unverifiedEmail = null;
      _statusMessage = null;
    });

    try {
      await _authService.signInWithEmail(email: email, password: password);
      await _persistRememberedEmail(email);
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _completeAuthentication();
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _unverifiedEmail = error.isEmailNotConfirmed ? email : null;
        _statusMessage = error.message;
        _statusTone = AquaSenseStatusTone.danger;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusMessage =
            'Unable to sign in right now. Please check your connection and try again.';
        _statusTone = AquaSenseStatusTone.danger;
      });
    }
  }

  Future<void> _handleResendVerification() async {
    final email = _unverifiedEmail;
    if (email == null || _isBusy || _isResendingVerification) return;
    FocusScope.of(context).unfocus();
    setState(() => _isResendingVerification = true);

    try {
      await _authService.resendSignupVerification(email);
      if (!mounted) return;
      setState(() {
        _isResendingVerification = false;
        _statusTone = AquaSenseStatusTone.success;
        _statusMessage =
            'Verification email resent to $email. Check your inbox and verify before signing in.';
      });
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isResendingVerification = false;
        _statusTone = AquaSenseStatusTone.danger;
        _statusMessage = error.message;
      });
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    if (widget.onGoogleSignIn != null) {
      widget.onGoogleSignIn!();
      return;
    }

    setState(() {
      _isGoogleSubmitting = true;
      _unverifiedEmail = null;
      _statusMessage = null;
    });

    final result = await executeGoogleSignIn(_authService);
    if (!mounted) return;

    setState(() {
      _isGoogleSubmitting = false;
      if (!result.authenticated && result.message != null) {
        _statusTone = result.tone;
        _statusMessage = result.message;
      }
    });

    if (result.authenticated) {
      _completeAuthentication();
    }
  }

  Future<void> _handleForgotPassword() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    if (widget.onForgotPassword != null) {
      widget.onForgotPassword!();
      return;
    }

    final emailError = validateAquaSenseEmail(_emailController.text);
    if (emailError != null) {
      setState(() {
        _statusTone = AquaSenseStatusTone.info;
        _statusMessage =
            'Enter your email address above first, then tap Forgot password? to receive a reset link.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _unverifiedEmail = null;
      _statusMessage = null;
    });

    try {
      await _authService.sendPasswordReset(_emailController.text.trim());
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusTone = AquaSenseStatusTone.success;
        _statusMessage =
            'If an account exists for ${_emailController.text.trim()}, a password reset email has been sent.';
      });
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusTone = AquaSenseStatusTone.danger;
        _statusMessage = error.message;
      });
    }
  }

  void _navigateToCreateAccount() {
    if (_isBusy) return;
    if (widget.onCreateAccount != null) {
      widget.onCreateAccount!();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => CreateAccountScreen(
          authService: _authService,
          repository: widget.repository,
          onAuthenticated: widget.onAuthenticated,
          onContinueAsGuest: widget.onContinueAsGuest,
        ),
      ),
    );
  }

  void _handleContinueAsGuest() {
    if (_isBusy) return;
    if (widget.onContinueAsGuest != null) {
      widget.onContinueAsGuest!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AquaSenseAuthPalette.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 460,
                    minHeight:
                        (constraints.maxHeight - 56).clamp(0.0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AquaSenseBrandHeader(
                            trailing: Navigator.of(context).canPop()
                                ? IconButton(
                                    tooltip: 'Back to dashboard',
                                    onPressed:
                                        _isBusy ? null : _handleContinueAsGuest,
                                    icon: const Icon(
                                      Icons.close,
                                      size: 20,
                                      color: AquaSenseAuthPalette.onSurfaceMuted,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AquaSenseAuthPalette.secondaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Community Access',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.2,
                                letterSpacing: 0.4,
                                fontWeight: FontWeight.w600,
                                color: AquaSenseAuthPalette.onSecondaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Welcome Back',
                            style: TextStyle(
                              fontSize: 28,
                              height: 1.21,
                              letterSpacing: -0.5,
                              fontWeight: FontWeight.w700,
                              color: AquaSenseAuthPalette.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Sign in to access your regional groundwater intelligence dashboard.',
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: AquaSenseAuthPalette.onSurfaceMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      AquaSenseFormCard(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AquaSenseAuthField(
                                label: 'Email Address',
                                child: TextFormField(
                                  key: const Key('signin_email_field'),
                                  controller: _emailController,
                                  enabled: !_isBusy,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  decoration: AquaSenseAuthField.decoration(
                                    hintText: 'Enter your email address',
                                    prefixIcon: Icons.mail_outline,
                                  ),
                                  validator: validateAquaSenseEmail,
                                ),
                              ),
                              const SizedBox(height: 16),
                              AquaSenseAuthField(
                                label: 'Password',
                                child: TextFormField(
                                  key: const Key('signin_password_field'),
                                  controller: _passwordController,
                                  enabled: !_isBusy,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  onFieldSubmitted: (_) => _handleSignIn(),
                                  decoration: AquaSenseAuthField.decoration(
                                    hintText: 'Enter your password',
                                    prefixIcon: Icons.lock_outline,
                                    suffixIcon: IconButton(
                                      key: const Key('signin_password_toggle'),
                                      tooltip: _obscurePassword
                                          ? 'Show password'
                                          : 'Hide password',
                                      onPressed: _isBusy
                                          ? null
                                          : () => setState(
                                                () => _obscurePassword =
                                                    !_obscurePassword,
                                              ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 20,
                                        color: AquaSenseAuthPalette
                                            .onSurfaceMuted,
                                      ),
                                    ),
                                  ),
                                  validator: (value) {
                                    if ((value ?? '').isEmpty) {
                                      return 'Please enter your password.';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: _isBusy
                                        ? null
                                        : () => setState(
                                              () => _rememberMe = !_rememberMe,
                                            ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: Checkbox(
                                            value: _rememberMe,
                                            activeColor:
                                                AquaSenseAuthPalette.primary,
                                            side: const BorderSide(
                                              color:
                                                  AquaSenseAuthPalette.outline,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            onChanged: _isBusy
                                                ? null
                                                : (value) => setState(
                                                      () => _rememberMe =
                                                          value ?? false,
                                                    ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Remember me',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: AquaSenseAuthPalette
                                                .onSurfaceMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _isBusy
                                        ? null
                                        : _handleForgotPassword,
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Forgot password?',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AquaSenseAuthPalette.secondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_statusMessage != null) ...[
                                const SizedBox(height: 12),
                                AquaSenseStatusBanner(
                                  message: _statusMessage!,
                                  tone: _statusTone,
                                ),
                                if (_unverifiedEmail != null) ...[
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: OutlinedButton.icon(
                                      key: const Key(
                                        'signin_resend_verification_button',
                                      ),
                                      onPressed: (_isBusy ||
                                              _isResendingVerification)
                                          ? null
                                          : _handleResendVerification,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            AquaSenseAuthPalette.secondary,
                                        side: const BorderSide(
                                          color: AquaSenseAuthPalette
                                              .outlineVariant,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      icon: _isResendingVerification
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.mark_email_read_outlined,
                                              size: 16,
                                            ),
                                      label: Text(
                                        _isResendingVerification
                                            ? 'Resending...'
                                            : 'Resend Verification Email',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                              const SizedBox(height: 16),
                              AquaSensePrimaryButton(
                                key: const Key('signin_submit_button'),
                                label: _isSubmitting ? 'Signing In...' : 'Sign In',
                                isLoading: _isSubmitting,
                                onPressed: _isBusy ? null : _handleSignIn,
                              ),
                              const SizedBox(height: 16),
                              AquaSenseGoogleAuthSection(
                                buttonKey: const Key('signin_google_button'),
                                isLoading: _isGoogleSubmitting,
                                enabled: !_isSubmitting,
                                onPressed: _handleGoogleSignIn,
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    "Don't have an account? ",
                                    style: TextStyle(
                                      fontSize: 13,
                                      color:
                                          AquaSenseAuthPalette.onSurfaceMuted,
                                    ),
                                  ),
                                  InkWell(
                                    key: const Key('signin_to_signup_link'),
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: _isBusy
                                        ? null
                                        : _navigateToCreateAccount,
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        'Create Account',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AquaSenseAuthPalette.secondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Center(
                                child: TextButton(
                                  key: const Key('signin_continue_guest_button'),
                                  onPressed: _isBusy
                                      ? null
                                      : _handleContinueAsGuest,
                                  style: TextButton.styleFrom(
                                    foregroundColor:
                                        AquaSenseAuthPalette.onSurfaceMuted,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Continue as Guest',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Smarter Groundwater Management for a Sustainable Tomorrow.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: AquaSenseAuthPalette.onSurfaceSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
