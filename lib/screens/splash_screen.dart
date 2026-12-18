import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../aquasense_dashboard.dart';

class AquaSenseSplashScreen extends StatefulWidget {
  const AquaSenseSplashScreen({super.key, this.onComplete});

  final VoidCallback? onComplete;

  @override
  State<AquaSenseSplashScreen> createState() =>
      _AquaSenseSplashScreenState();
}

class _AquaSenseSplashScreenState
    extends State<AquaSenseSplashScreen> {
  late final VideoPlayerController _controller;

  Timer? _fallbackTimer;

  bool _initialized = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.asset(
      'assets/videos/splash_animation.mp4',
    );

    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      await _controller.initialize().timeout(
        const Duration(seconds: 10),
      );

      if (!mounted) return;

      await _controller.setLooping(false);
      await _controller.setVolume(0.0);

      if (!mounted) return;

      _controller.addListener(_videoListener);

      setState(() {
        _initialized = true;
      });

      _fallbackTimer = Timer(
        _controller.value.duration +
            const Duration(seconds: 2),
        _navigateToDashboard,
      );

      await _controller.play();
    } catch (error) {
      debugPrint('Splash video error: $error');

      if (mounted) {
        _navigateToDashboard();
      }
    }
  }

  void _videoListener() {
    if (!mounted || _navigated) return;

    final video = _controller.value;

    if (video.hasError || video.isCompleted) {
      _navigateToDashboard();
    }
  }

  void _navigateToDashboard() {
    if (!mounted || _navigated) return;

    _navigated = true;
    _fallbackTimer?.cancel();

    if (widget.onComplete != null) {
      widget.onComplete!();
      return;
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(
          milliseconds: 500,
        ),
        pageBuilder: (context, animation, secondaryAnimation) {
          return const AquaSenseDashboard();
        },
        transitionsBuilder: (
          context,
          animation,
          secondaryAnimation,
          child,
        ) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller.removeListener(_videoListener);
    _controller.dispose();
    super.dispose();
  }

  @override
Widget build(BuildContext context) {
  return Scaffold(
    backgroundColor: Colors.white,
    body: SizedBox.expand(
      child: Center(
        child: _initialized
            ? Transform.scale(
                scale: 1.5,
                child: AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                ),
              )
            : const CircularProgressIndicator(
                color: Color(0xFF168AAD),
              ),
      ),
    ),
  );
} 
    }