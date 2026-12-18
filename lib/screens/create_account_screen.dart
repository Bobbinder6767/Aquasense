import 'package:flutter/material.dart';

import '../repositories/groundwater_repository.dart';
import '../services/auth_service.dart';
import '../widgets/aquasense_brand_widgets.dart';
import 'sign_in_screen.dart';

/// Payload collected from the Stitch Create Account form.
class CreateAccountFormData {
  const CreateAccountFormData({
    required this.fullName,
    required this.email,
    required this.password,
    this.state = 'Maharashtra',
    required this.district,
    this.villageOrCity,
  });

  final String fullName;
  final String email;
  final String password;
  final String state;
  final String district;
  final String? villageOrCity;
}

/// Stitch-inspired Mobile Create Account screen connected to Supabase Auth.
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({
    super.key,
    this.authService,
    this.repository,
    this.onAuthenticated,
    this.onSignIn,
    this.onContinueAsGuest,
    this.onCreateAccountSubmit,
    this.onGoogleSignIn,
  });

  final AuthService? authService;
  final GroundwaterRepository? repository;
  final VoidCallback? onAuthenticated;
  final VoidCallback? onSignIn;
  final VoidCallback? onContinueAsGuest;
  final ValueChanged<CreateAccountFormData>? onCreateAccountSubmit;
  final VoidCallback? onGoogleSignIn;

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  static const String _maharashtraState = 'Maharashtra';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final TextEditingController _villageController = TextEditingController();

  late final AuthService _authService;
  late final GroundwaterRepository _repository;
  List<String> _districts = const [];
  String? _selectedDistrict;
  bool _isLoadingDistricts = true;
  String? _districtLoadError;
  int _districtLoadSeq = 0;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptedTerms = false;
  bool _showTermsError = false;
  bool _isSubmitting = false;
  bool _isGoogleSubmitting = false;
  bool _isResendingVerification = false;
  String? _pendingVerificationEmail;
  String? _statusMessage;
  AquaSenseStatusTone _statusTone = AquaSenseStatusTone.info;

  bool get _isBusy => _isSubmitting || _isGoogleSubmitting;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    _repository = widget.repository ?? GroundwaterRepository();
    _loadDistricts();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _villageController.dispose();
    super.dispose();
  }

  Future<void> _loadDistricts() async {
    final seq = ++_districtLoadSeq;
    if (mounted) {
      setState(() {
        _isLoadingDistricts = true;
        _districtLoadError = null;
      });
    }

    try {
      final records = await _repository.getDistricts();
      if (!mounted || seq != _districtLoadSeq) return;

      final seen = <String>{};
      final names = <String>[];
      for (final item in records) {
        final state = (item.state ?? '').trim().toLowerCase();
        if (state.isNotEmpty && state != 'maharashtra') {
          continue;
        }
        final trimmedName = item.name.trim();
        if (trimmedName.isEmpty) continue;
        if (seen.add(trimmedName.toLowerCase())) {
          names.add(trimmedName);
        }
      }
      names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      String? nextSelected = _selectedDistrict;
      if (nextSelected == null || !names.contains(nextSelected)) {
        nextSelected = names.isEmpty ? null : names.first;
      }

      setState(() {
        _districts = names;
        _selectedDistrict = nextSelected;
        _isLoadingDistricts = false;
        _districtLoadError = null;
      });
    } catch (_) {
      if (!mounted || seq != _districtLoadSeq) return;
      setState(() {
        _districts = const [];
        _selectedDistrict = null;
        _isLoadingDistricts = false;
        _districtLoadError =
            'Unable to load Maharashtra districts. Please check your connection and try again.';
      });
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

  Future<void> _handleSubmit() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    final formValid = _formKey.currentState?.validate() ?? false;
    setState(() {
      _showTermsError = !_acceptedTerms;
    });

    final selectedDistrict = _selectedDistrict;
    if (!formValid || !_acceptedTerms || selectedDistrict == null) {
      return;
    }

    final village = _villageController.text.trim();
    final data = CreateAccountFormData(
      fullName: _fullNameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
      state: _maharashtraState,
      district: selectedDistrict,
      villageOrCity: village.isEmpty ? null : village,
    );

    if (widget.onCreateAccountSubmit != null) {
      widget.onCreateAccountSubmit!(data);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _pendingVerificationEmail = null;
      _statusMessage = null;
    });

    try {
      final outcome = await _authService.signUpWithEmail(
        fullName: data.fullName,
        email: data.email,
        password: data.password,
        state: data.state,
        district: data.district,
        villageOrCity: data.villageOrCity,
      );
      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (outcome.requiresEmailVerification) {
        setState(() {
          _pendingVerificationEmail = outcome.email;
          _statusTone = AquaSenseStatusTone.success;
          _statusMessage =
              'Account created for ${outcome.email}. Please check your inbox and verify your email address before signing in.';
        });
      } else {
        _completeAuthentication();
      }
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusTone = AquaSenseStatusTone.danger;
        _statusMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusTone = AquaSenseStatusTone.danger;
        _statusMessage =
            'Unable to create account right now. Please check your connection and try again.';
      });
    }
  }

  Future<void> _handleResendVerification() async {
    final email = _pendingVerificationEmail;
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
            'Verification email resent to $email. Please check your inbox and spam folder before signing in.';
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
      _pendingVerificationEmail = null;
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

  void _navigateToSignIn() {
    if (_isBusy) return;
    if (widget.onSignIn != null) {
      widget.onSignIn!();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SignInScreen(
          authService: _authService,
          repository: widget.repository,
          initialEmail: _pendingVerificationEmail,
          onAuthenticated: widget.onAuthenticated,
          onContinueAsGuest: widget.onContinueAsGuest,
        ),
      ),
    );
  }

  Widget _buildDistrictField() {
    if (_isLoadingDistricts) {
      return TextFormField(
        key: const Key('signup_district_loading_field'),
        readOnly: true,
        enabled: false,
        decoration: AquaSenseAuthField.decoration(
          hintText: 'Loading Maharashtra districts...',
          fillColor: AquaSenseAuthPalette.surfaceCard,
          suffixIcon: const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        validator: (_) =>
            'Maharashtra districts are still loading. Please wait.',
      );
    }

    if (_districtLoadError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('signup_district_error_field'),
            readOnly: true,
            enabled: false,
            decoration: AquaSenseAuthField.decoration(
              hintText: 'Unable to load Maharashtra districts',
              fillColor: AquaSenseAuthPalette.surfaceCard,
            ),
            validator: (_) => 'Please retry loading Maharashtra districts.',
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  _districtLoadError!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AquaSenseAuthPalette.danger,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('signup_districts_retry_button'),
                onPressed: _isBusy ? null : _loadDistricts,
                style: TextButton.styleFrom(
                  foregroundColor: AquaSenseAuthPalette.secondary,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ],
      );
    }

    if (_districts.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('signup_district_empty_field'),
            readOnly: true,
            enabled: false,
            decoration: AquaSenseAuthField.decoration(
              hintText: 'No Maharashtra districts available',
              fillColor: AquaSenseAuthPalette.surfaceCard,
            ),
            validator: (_) => 'No Maharashtra districts are available right now.',
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'No Maharashtra districts were found in the groundwater dataset.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AquaSenseAuthPalette.onSurfaceMuted,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('signup_districts_retry_button'),
                onPressed: _isBusy ? null : _loadDistricts,
                style: TextButton.styleFrom(
                  foregroundColor: AquaSenseAuthPalette.secondary,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ],
      );
    }

    return DropdownButtonFormField<String>(
      key: ValueKey(
        'signup_district_${_districts.length}_${_selectedDistrict ?? ''}',
      ),
      initialValue: _selectedDistrict,
      isExpanded: true,
      decoration: AquaSenseAuthField.decoration(
        hintText: 'Select Maharashtra district',
        fillColor: AquaSenseAuthPalette.surfaceCard,
      ),
      items: [
        for (final district in _districts)
          DropdownMenuItem<String>(
            value: district,
            child: Text(district),
          ),
      ],
      validator: (value) {
        if ((value ?? '').trim().isEmpty) {
          return 'Please select your district.';
        }
        return null;
      },
      onChanged: _isBusy
          ? null
          : (district) {
              if (district != null) {
                setState(() => _selectedDistrict = district);
              }
            },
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
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  const SizedBox(height: 16),
                  const Text(
                    'Create Your Account',
                    style: TextStyle(
                      fontSize: 28,
                      height: 1.21,
                      letterSpacing: -0.5,
                      fontWeight: FontWeight.w700,
                      color: AquaSenseAuthPalette.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Join AquaSense and make smarter groundwater management decisions.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AquaSenseAuthPalette.onSurfaceMuted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  AquaSenseFormCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AquaSenseAuthField(
                            label: 'Full Name',
                            child: TextFormField(
                              key: const Key('signup_name_field'),
                              controller: _fullNameController,
                              enabled: !_isBusy,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.name],
                              decoration: AquaSenseAuthField.decoration(
                                hintText: 'Rahul Kulkarni',
                              ),
                              validator: (value) {
                                if ((value ?? '').trim().isEmpty) {
                                  return 'Please enter your full name.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 14),
                          AquaSenseAuthField(
                            label: 'Email Address',
                            child: TextFormField(
                              key: const Key('signup_email_field'),
                              controller: _emailController,
                              enabled: !_isBusy,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: AquaSenseAuthField.decoration(
                                hintText: 'aarav.kulkarni@example.com',
                              ),
                              validator: validateAquaSenseEmail,
                            ),
                          ),
                          const SizedBox(height: 14),
                          AquaSenseAuthField(
                            label: 'Password',
                            child: TextFormField(
                              key: const Key('signup_password_field'),
                              controller: _passwordController,
                              enabled: !_isBusy,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.newPassword],
                              decoration: AquaSenseAuthField.decoration(
                                hintText: 'Create a strong password',
                                suffixIcon: IconButton(
                                  key: const Key('signup_password_toggle'),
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
                                    color: AquaSenseAuthPalette.onSurfaceMuted,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                final password = value ?? '';
                                if (password.isEmpty) {
                                  return 'Please enter a password.';
                                }
                                if (password.length < 8) {
                                  return 'Password must be at least 8 characters.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 14),
                          AquaSenseAuthField(
                            label: 'Confirm Password',
                            child: TextFormField(
                              key: const Key('signup_confirm_password_field'),
                              controller: _confirmPasswordController,
                              enabled: !_isBusy,
                              obscureText: _obscureConfirmPassword,
                              textInputAction: TextInputAction.next,
                              decoration: AquaSenseAuthField.decoration(
                                hintText: 'Re-enter your password',
                                suffixIcon: IconButton(
                                  key: const Key(
                                    'signup_confirm_password_toggle',
                                  ),
                                  tooltip: _obscureConfirmPassword
                                      ? 'Show confirm password'
                                      : 'Hide confirm password',
                                  onPressed: _isBusy
                                      ? null
                                      : () => setState(
                                            () => _obscureConfirmPassword =
                                                !_obscureConfirmPassword,
                                          ),
                                  icon: Icon(
                                    _obscureConfirmPassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                    color: AquaSenseAuthPalette.onSurfaceMuted,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if ((value ?? '').isEmpty) {
                                  return 'Please confirm your password.';
                                }
                                if (value != _passwordController.text) {
                                  return 'Passwords do not match.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 14),
                          AquaSenseAuthField(
                            label: 'District',
                            child: _buildDistrictField(),
                          ),
                          const SizedBox(height: 14),
                          AquaSenseAuthField(
                            label: 'Village / City',
                            optionalSuffix: true,
                            child: TextFormField(
                              key: const Key('signup_village_field'),
                              controller: _villageController,
                              enabled: !_isBusy,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.done,
                              decoration: AquaSenseAuthField.decoration(
                                hintText: 'e.g., Baramati',
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: _isBusy
                                ? null
                                : () => setState(() {
                                      _acceptedTerms = !_acceptedTerms;
                                      if (_acceptedTerms) {
                                        _showTermsError = false;
                                      }
                                    }),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: Checkbox(
                                    key: const Key('signup_terms_checkbox'),
                                    value: _acceptedTerms,
                                    activeColor: AquaSenseAuthPalette.primary,
                                    side: const BorderSide(
                                      color: AquaSenseAuthPalette.outline,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    onChanged: _isBusy
                                        ? null
                                        : (value) => setState(() {
                                              _acceptedTerms = value ?? false;
                                              if (_acceptedTerms) {
                                                _showTermsError = false;
                                              }
                                            }),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      text: 'I agree to the ',
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.4,
                                        color: AquaSenseAuthPalette
                                            .onSurfaceMuted,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: 'Terms of Service',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                AquaSenseAuthPalette.secondary,
                                          ),
                                        ),
                                        TextSpan(text: ' and '),
                                        TextSpan(
                                          text: 'Privacy Policy',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                AquaSenseAuthPalette.secondary,
                                          ),
                                        ),
                                        TextSpan(text: '.'),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_showTermsError) ...[
                            const SizedBox(height: 6),
                            const Text(
                              'Please agree to the Terms of Service and Privacy Policy.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AquaSenseAuthPalette.danger,
                              ),
                            ),
                          ],
                          if (_statusMessage != null) ...[
                            const SizedBox(height: 12),
                            AquaSenseStatusBanner(
                              message: _statusMessage!,
                              tone: _statusTone,
                            ),
                            if (_pendingVerificationEmail != null) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    key: const Key(
                                      'signup_resend_verification_button',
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
                                  TextButton(
                                    key: const Key(
                                      'signup_verified_signin_button',
                                    ),
                                    onPressed:
                                        _isBusy ? null : _navigateToSignIn,
                                    style: TextButton.styleFrom(
                                      foregroundColor:
                                          AquaSenseAuthPalette.secondary,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text(
                                      'Go to Sign In',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                          const SizedBox(height: 18),
                          AquaSensePrimaryButton(
                            key: const Key('signup_submit_button'),
                            label: _isSubmitting
                                ? 'Creating Account...'
                                : 'Create Account',
                            isLoading: _isSubmitting,
                            onPressed: _isBusy ? null : _handleSubmit,
                          ),
                          const SizedBox(height: 16),
                          AquaSenseGoogleAuthSection(
                            buttonKey: const Key('signup_google_button'),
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
                                'Already registered? ',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AquaSenseAuthPalette.onSurfaceMuted,
                                ),
                              ),
                              InkWell(
                                key: const Key('signup_to_signin_link'),
                                borderRadius: BorderRadius.circular(4),
                                onTap:
                                    _isBusy ? null : _navigateToSignIn,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'Sign In',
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
                              key: const Key('signup_continue_guest_button'),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
