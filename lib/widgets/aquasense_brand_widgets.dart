import 'package:flutter/material.dart';

import '../services/auth_service.dart';

/// Design tokens from the Stitch mobile onboarding and auth specification.
class AquaSenseAuthPalette {
  AquaSenseAuthPalette._();

  static const Color primary = Color(0xFF102A43);
  static const Color oceanBlue = Color(0xFF168AAD);
  static const Color aqua = Color(0xFF48CAE4);
  static const Color aquaSoft = Color(0xFFD6F6FF);
  static const Color tealGreen = Color(0xFF2A9D8F);
  static const Color secondary = Color(0xFF006782);
  static const Color secondaryContainer = Color(0xFFDFF4FF);
  static const Color onSecondaryContainer = Color(0xFF003545);
  static const Color primaryContainer = Color(0xFFD1E4FF);
  static const Color successContainer = Color(0xFFE0F5F2);
  static const Color onSuccessContainer = Color(0xFF003731);
  static const Color surface = Color(0xFFF4F8FB);
  static const Color surfaceCard = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFEAF1F8);
  static const Color onSurface = Color(0xFF102A43);
  static const Color onSurfaceMuted = Color(0xFF505F76);
  static const Color onSurfaceSubtle = Color(0xFF606E84);
  static const Color outline = Color(0xFF8292AA);
  static const Color outlineVariant = Color(0xFFDCE5EF);
  static const Color danger = Color(0xFFBA1A1A);
  static const Color dangerContainer = Color(0xFFFFEDEA);
  static const Color onDangerContainer = Color(0xFF690005);
}

/// Shared Stitch brand mark (`36x36` navy badge + "AquaSense" wordmark).
class AquaSenseBrandHeader extends StatelessWidget {
  const AquaSenseBrandHeader({super.key, this.trailing});

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AquaSenseAuthPalette.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: const CustomPaint(
            size: Size(22, 22),
            painter: _AquaSenseEmblemPainter(),
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'AquaSense',
          style: TextStyle(
            fontSize: 16,
            height: 1.5,
            letterSpacing: -0.1,
            fontWeight: FontWeight.w600,
            color: AquaSenseAuthPalette.onSurface,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: trailing!,
            ),
          ),
        ],
      ],
    );
  }
}

/// Shared Stitch card container for auth forms.
class AquaSenseFormCard extends StatelessWidget {
  const AquaSenseFormCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AquaSenseAuthPalette.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AquaSenseAuthPalette.outlineVariant),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A102A43),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Shared Stitch field label and input decoration helpers.
class AquaSenseAuthField extends StatelessWidget {
  const AquaSenseAuthField({
    super.key,
    required this.label,
    required this.child,
    this.optionalSuffix = false,
  });

  final String label;
  final Widget child;
  final bool optionalSuffix;

  static InputDecoration decoration({
    required String hintText,
    IconData? prefixIcon,
    Widget? suffixIcon,
    Color fillColor = AquaSenseAuthPalette.surface,
  }) {
    const baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: AquaSenseAuthPalette.outlineVariant),
    );
    const focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: AquaSenseAuthPalette.secondary, width: 1.5),
    );
    const errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: AquaSenseAuthPalette.danger),
    );

    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontSize: 14,
        color: AquaSenseAuthPalette.onSurfaceMuted,
      ),
      filled: true,
      fillColor: fillColor,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(
        horizontal: prefixIcon == null ? 12 : 0,
        vertical: 13,
      ),
      prefixIcon: prefixIcon == null
          ? null
          : Icon(
              prefixIcon,
              size: 18,
              color: AquaSenseAuthPalette.onSurfaceMuted,
            ),
      suffixIcon: suffixIcon,
      border: baseBorder,
      enabledBorder: baseBorder,
      focusedBorder: focusedBorder,
      errorBorder: errorBorder,
      focusedErrorBorder: errorBorder,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: const TextStyle(
              fontSize: 12,
              height: 1.33,
              letterSpacing: 0.2,
              fontWeight: FontWeight.w600,
              color: AquaSenseAuthPalette.onSurface,
            ),
            children: optionalSuffix
                ? const [
                    TextSpan(
                      text: ' (optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: AquaSenseAuthPalette.onSurfaceMuted,
                      ),
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// Primary full-width Stitch button (`minHeight: 48`, navy background).
class AquaSensePrimaryButton extends StatelessWidget {
  const AquaSensePrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.trailingIcon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? trailingIcon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AquaSenseAuthPalette.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AquaSenseAuthPalette.primary.withAlpha(170),
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          elevation: 1,
        ),
        onPressed: isLoading ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!isLoading && trailingIcon != null) ...[
              const SizedBox(width: 8),
              Icon(trailingIcon, size: 18),
            ],
          ],
        ),
      ),
    );
  }
}

enum AquaSenseStatusTone { info, success, danger }

/// Inline Stitch status banner for authentication errors, confirmations, or notes.
class AquaSenseStatusBanner extends StatelessWidget {
  const AquaSenseStatusBanner({
    super.key,
    required this.message,
    this.tone = AquaSenseStatusTone.info,
  });

  final String message;
  final AquaSenseStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color border, Color fg, IconData icon) = switch (tone) {
      AquaSenseStatusTone.info => (
          AquaSenseAuthPalette.secondaryContainer,
          AquaSenseAuthPalette.oceanBlue.withAlpha(80),
          AquaSenseAuthPalette.onSecondaryContainer,
          Icons.info_outline,
        ),
      AquaSenseStatusTone.success => (
          AquaSenseAuthPalette.successContainer,
          AquaSenseAuthPalette.tealGreen.withAlpha(90),
          AquaSenseAuthPalette.onSuccessContainer,
          Icons.check_circle_outline,
        ),
      AquaSenseStatusTone.danger => (
          AquaSenseAuthPalette.dangerContainer,
          AquaSenseAuthPalette.danger.withAlpha(90),
          AquaSenseAuthPalette.onDangerContainer,
          Icons.error_outline,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared email validation helper for Sign In and Create Account forms.
String? validateAquaSenseEmail(String? value) {
  final trimmed = (value ?? '').trim();
  if (trimmed.isEmpty) {
    return 'Please enter your email address.';
  }
  final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  if (!emailPattern.hasMatch(trimmed)) {
    return 'Please enter a valid email address.';
  }
  return null;
}

/// Shared Google "G" emblem painter matching the Stitch SSO button SVG.
class GoogleMarkIcon extends StatelessWidget {
  const GoogleMarkIcon({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _GoogleLogoPainter(),
    );
  }
}

/// Shared "OR CONTINUE WITH" divider and "Continue with Google" button.
class AquaSenseGoogleAuthSection extends StatelessWidget {
  const AquaSenseGoogleAuthSection({
    super.key,
    required this.buttonKey,
    required this.onPressed,
    this.isLoading = false,
    this.enabled = true,
  });

  final Key buttonKey;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && !isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Expanded(
              child: Divider(
                color: AquaSenseAuthPalette.outlineVariant,
                height: 1,
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR CONTINUE WITH',
                style: TextStyle(
                  fontSize: 11.5,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: AquaSenseAuthPalette.onSurfaceMuted,
                ),
              ),
            ),
            Expanded(
              child: Divider(
                color: AquaSenseAuthPalette.outlineVariant,
                height: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: OutlinedButton(
            key: buttonKey,
            style: OutlinedButton.styleFrom(
              backgroundColor: AquaSenseAuthPalette.surfaceCard,
              foregroundColor: AquaSenseAuthPalette.onSurface,
              side: const BorderSide(
                color: AquaSenseAuthPalette.outlineVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: canTap ? onPressed : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading) ...[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Connecting to Google...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AquaSenseAuthPalette.onSurface,
                    ),
                  ),
                ] else ...[
                  const GoogleMarkIcon(size: 18),
                  const SizedBox(width: 10),
                  const Text(
                    'Continue with Google',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AquaSenseAuthPalette.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Result of invoking [executeGoogleSignIn] from an authentication screen.
class GoogleSignInUiResult {
  const GoogleSignInUiResult._({
    required this.authenticated,
    this.message,
    this.tone = AquaSenseStatusTone.info,
  });

  const GoogleSignInUiResult.authenticated() : this._(authenticated: true);

  const GoogleSignInUiResult.message(
    String message, {
    AquaSenseStatusTone tone = AquaSenseStatusTone.info,
  }) : this._(authenticated: false, message: message, tone: tone);

  final bool authenticated;
  final String? message;
  final AquaSenseStatusTone tone;
}

/// Shared Google Sign-In flow for Sign In and Create Account screens.
Future<GoogleSignInUiResult> executeGoogleSignIn(
  AuthService authService,
) async {
  if (!authService.isGoogleOAuthConfigured) {
    return const GoogleSignInUiResult.message(
      'Google Sign-In is not configured yet. Add GOOGLE_WEB_CLIENT_ID to .env and rebuild the app.',
    );
  }

  try {
    final response = await authService.signInWithGoogle();
    if (response == null) {
      return const GoogleSignInUiResult.message(
        'Google sign-in was cancelled.',
      );
    }
    return const GoogleSignInUiResult.authenticated();
  } on AuthActionException catch (error) {
    return GoogleSignInUiResult.message(
      error.message,
      tone: AquaSenseStatusTone.danger,
    );
  } catch (_) {
    return const GoogleSignInUiResult.message(
      'Unable to sign in with Google right now. Please try again.',
      tone: AquaSenseStatusTone.danger,
    );
  }
}

class _AquaSenseEmblemPainter extends CustomPainter {
  const _AquaSenseEmblemPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    canvas.scale(sx, sy);

    final tubePaint = Paint()
      ..color = AquaSenseAuthPalette.aqua
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10.5, 4, 3, 14),
        const Radius.circular(1),
      ),
      tubePaint,
    );

    final wave1 = Path()
      ..moveTo(5, 13)
      ..cubicTo(8, 11.5, 16, 14.5, 19, 13);
    canvas.drawPath(
      wave1,
      Paint()
        ..color = AquaSenseAuthPalette.oceanBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );

    final wave2 = Path()
      ..moveTo(6, 17.5)
      ..cubicTo(9, 16, 15, 19, 18, 17.5);
    canvas.drawPath(
      wave2,
      Paint()
        ..color = AquaSenseAuthPalette.aqua
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    final pulse = Path()
      ..moveTo(4, 8.5)
      ..lineTo(8, 8.5)
      ..lineTo(9.5, 6.5)
      ..lineTo(11.5, 10)
      ..lineTo(13.5, 7)
      ..lineTo(15, 8.5)
      ..lineTo(20, 8.5);
    canvas.drawPath(
      pulse,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width * 0.42;
    final strokeWidth = size.width * 0.18;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Red top arc
    canvas.drawArc(
      rect,
      -2.45,
      1.75,
      false,
      paint..color = const Color(0xFFEA4335),
    );
    // Yellow left arc
    canvas.drawArc(
      rect,
      2.35,
      1.48,
      false,
      paint..color = const Color(0xFFFBBC05),
    );
    // Green bottom arc
    canvas.drawArc(
      rect,
      0.72,
      1.63,
      false,
      paint..color = const Color(0xFF34A853),
    );
    // Blue right arc
    canvas.drawArc(
      rect,
      -0.12,
      0.86,
      false,
      paint..color = const Color(0xFF4285F4),
    );
    // Blue horizontal bar of the G
    canvas.drawLine(
      Offset(cx, cy),
      Offset(cx + radius + strokeWidth * 0.45, cy),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
