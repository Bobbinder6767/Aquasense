import 'package:flutter/material.dart';

import '../widgets/aquasense_brand_widgets.dart';

/// Stitch-inspired first-launch Welcome & Onboarding screen for AquaSense.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    super.key,
    required this.onGetStarted,
    required this.onSignIn,
    this.onContinueAsGuest,
  });

  final VoidCallback onGetStarted;
  final VoidCallback onSignIn;
  final VoidCallback? onContinueAsGuest;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AquaSenseAuthPalette.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 460,
                    minHeight: (constraints.maxHeight - 40).clamp(0.0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AquaSenseBrandHeader(
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AquaSenseAuthPalette.secondaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'AI-POWERED WATER INTELLIGENCE',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.2,
                              letterSpacing: 0.4,
                              fontWeight: FontWeight.w600,
                              color: AquaSenseAuthPalette.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AquaSenseAuthPalette.surfaceCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AquaSenseAuthPalette.outlineVariant,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0A102A43),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Semantics(
                          label:
                              'Illustration of geographical landscape, underground aquifer layers, monitoring well, and telemetry signals',
                          child: const AspectRatio(
                            aspectRatio: 330 / 176,
                            child: CustomPaint(
                              painter: _AquiferLandscapePainter(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Understand Groundwater. Predict Tomorrow.',
                            style: TextStyle(
                              fontSize: 24,
                              height: 1.22,
                              letterSpacing: -0.4,
                              fontWeight: FontWeight.w700,
                              color: AquaSenseAuthPalette.onSurface,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Monitor groundwater levels, forecast water availability, identify scarcity risks, and make smarter conservation decisions with AI-powered insights.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: AquaSenseAuthPalette.onSurfaceMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _FeatureHighlightCard(
                            icon: Icons.sensors,
                            iconBackground:
                                AquaSenseAuthPalette.secondaryContainer,
                            iconColor:
                                AquaSenseAuthPalette.onSecondaryContainer,
                            title: 'Monitor',
                            description:
                                'Track groundwater levels and rainfall patterns.',
                          ),
                          SizedBox(height: 10),
                          _FeatureHighlightCard(
                            icon: Icons.auto_awesome,
                            iconBackground:
                                AquaSenseAuthPalette.successContainer,
                            iconColor: AquaSenseAuthPalette.onSuccessContainer,
                            title: 'Predict',
                            description:
                                'Forecast groundwater trends and identify vulnerable regions.',
                          ),
                          SizedBox(height: 10),
                          _FeatureHighlightCard(
                            icon: Icons.eco_outlined,
                            iconBackground:
                                AquaSenseAuthPalette.primaryContainer,
                            iconColor: AquaSenseAuthPalette.primary,
                            title: 'Conserve',
                            description:
                                'Discover actionable strategies for sustainable water management.',
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AquaSensePrimaryButton(
                            label: 'Get Started',
                            trailingIcon: Icons.arrow_forward,
                            onPressed: onGetStarted,
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Already have an account? ',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AquaSenseAuthPalette.onSurfaceMuted,
                                ),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: onSignIn,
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
                          if (onContinueAsGuest != null) ...[
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: onContinueAsGuest,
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
                          ],
                        ],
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

class _FeatureHighlightCard extends StatelessWidget {
  const _FeatureHighlightCard({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AquaSenseAuthPalette.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AquaSenseAuthPalette.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    letterSpacing: 0.2,
                    fontWeight: FontWeight.w600,
                    color: AquaSenseAuthPalette.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AquaSenseAuthPalette.onSurfaceMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AquiferLandscapePainter extends CustomPainter {
  const _AquiferLandscapePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 330.0;
    final sy = size.height / 176.0;
    canvas.save();
    canvas.scale(sx, sy);

    final clipRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 330, 176),
      const Radius.circular(10),
    );
    canvas.clipRRect(clipRect);

    // Sky background & contour line
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 330, 176),
      Paint()..color = AquaSenseAuthPalette.surface,
    );
    final skyContour = Path()
      ..moveTo(12, 34)
      ..cubicTo(72, 22, 132, 42, 192, 28)
      ..cubicTo(252, 14, 290, 32, 320, 24);
    canvas.drawPath(
      skyContour,
      Paint()
        ..color = AquaSenseAuthPalette.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Surface geographical landscape
    final surfaceFill = Path()
      ..moveTo(0, 78)
      ..cubicTo(55, 62, 110, 74, 165, 68)
      ..cubicTo(220, 62, 275, 50, 330, 66)
      ..lineTo(330, 88)
      ..lineTo(0, 88)
      ..close();
    canvas.drawPath(
      surfaceFill,
      Paint()..color = AquaSenseAuthPalette.successContainer,
    );
    final surfaceLine = Path()
      ..moveTo(0, 78)
      ..cubicTo(55, 62, 110, 74, 165, 68)
      ..cubicTo(220, 62, 275, 50, 330, 66);
    canvas.drawPath(
      surfaceLine,
      Paint()
        ..color = AquaSenseAuthPalette.tealGreen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Subsurface soil strata
    final soilPath = Path()
      ..moveTo(0, 88)
      ..lineTo(330, 88)
      ..lineTo(330, 116)
      ..cubicTo(255, 122, 185, 110, 110, 118)
      ..cubicTo(65, 123, 25, 116, 0, 114)
      ..close();
    canvas.drawPath(
      soilPath,
      Paint()..color = AquaSenseAuthPalette.surfaceSubtle,
    );

    // Underground saturated aquifer layer
    final aquiferPath = Path()
      ..moveTo(0, 114)
      ..cubicTo(25, 116, 65, 123, 110, 118)
      ..cubicTo(185, 110, 255, 122, 330, 116)
      ..lineTo(330, 152)
      ..cubicTo(250, 158, 175, 146, 95, 154)
      ..cubicTo(50, 158, 20, 152, 0, 148)
      ..close();
    canvas.drawPath(
      aquiferPath,
      Paint()..color = AquaSenseAuthPalette.aquaSoft,
    );

    final aquiferWave1 = Path()
      ..moveTo(8, 131)
      ..cubicTo(70, 124, 140, 138, 215, 129)
      ..cubicTo(265, 123, 300, 130, 324, 128);
    canvas.drawPath(
      aquiferWave1,
      Paint()
        ..color = AquaSenseAuthPalette.oceanBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    final aquiferWave2 = Path()
      ..moveTo(16, 142)
      ..cubicTo(82, 136, 152, 148, 224, 140)
      ..cubicTo(272, 135, 302, 141, 322, 139);
    canvas.drawPath(
      aquiferWave2,
      Paint()
        ..color = AquaSenseAuthPalette.aqua
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // Deep bedrock layer
    final bedrockPath = Path()
      ..moveTo(0, 148)
      ..cubicTo(20, 152, 50, 158, 95, 154)
      ..cubicTo(175, 146, 250, 158, 330, 152)
      ..lineTo(330, 176)
      ..lineTo(0, 176)
      ..close();
    canvas.drawPath(
      bedrockPath,
      Paint()..color = AquaSenseAuthPalette.primary,
    );

    // Groundwater monitoring well (piezometer)
    final wellShaft = RRect.fromRectAndRadius(
      const Rect.fromLTWH(157, 42, 12, 102),
      const Radius.circular(2),
    );
    canvas.drawRRect(wellShaft, Paint()..color = Colors.white);
    canvas.drawRRect(
      wellShaft,
      Paint()
        ..color = AquaSenseAuthPalette.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawRect(
      const Rect.fromLTWH(159, 114, 8, 28),
      Paint()..color = AquaSenseAuthPalette.aqua,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(152, 36, 22, 8),
        const Radius.circular(2),
      ),
      Paint()..color = AquaSenseAuthPalette.primary,
    );
    canvas.drawCircle(
      const Offset(163, 40),
      2,
      Paint()..color = AquaSenseAuthPalette.aqua,
    );

    // Data visualization telemetry signals
    final signal1 = Path()
      ..moveTo(174, 34)
      ..cubicTo(182, 26, 192, 26, 200, 34);
    canvas.drawPath(
      signal1,
      Paint()
        ..color = AquaSenseAuthPalette.oceanBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    final signal2 = Path()
      ..moveTo(178, 26)
      ..cubicTo(188, 18, 198, 18, 208, 26);
    canvas.drawPath(
      signal2,
      Paint()
        ..color = AquaSenseAuthPalette.aqua
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );

    // Floating analytics mini-card
    final miniCard = RRect.fromRectAndRadius(
      const Rect.fromLTWH(218, 20, 92, 32),
      const Radius.circular(6),
    );
    canvas.drawRRect(miniCard, Paint()..color = Colors.white);
    canvas.drawRRect(
      miniCard,
      Paint()
        ..color = AquaSenseAuthPalette.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final sparkline = Path()
      ..moveTo(228, 42)
      ..lineTo(242, 36)
      ..lineTo(256, 39)
      ..lineTo(270, 30)
      ..lineTo(284, 33)
      ..lineTo(298, 26);
    canvas.drawPath(
      sparkline,
      Paint()
        ..color = AquaSenseAuthPalette.oceanBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      const Offset(298, 26),
      2.5,
      Paint()..color = AquaSenseAuthPalette.tealGreen,
    );

    // Map markers on landscape
    _drawMarker(canvas, const Offset(56, 68), 5, AquaSenseAuthPalette.primary);
    _drawMarker(canvas, const Offset(272, 58), 5, AquaSenseAuthPalette.tealGreen);
    _drawMarker(canvas, const Offset(104, 70), 4, AquaSenseAuthPalette.oceanBlue);

    canvas.restore();
  }

  void _drawMarker(Canvas canvas, Offset center, double radius, Color fill) {
    canvas.drawCircle(center, radius, Paint()..color = fill);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
