import 'package:shared_preferences/shared_preferences.dart';

/// Persists first-launch onboarding completion using [SharedPreferences].
class OnboardingService {
  OnboardingService._();

  static const String _completedKey = 'aquasense_onboarding_completed';

  /// Returns whether the user has already completed or dismissed onboarding.
  static Future<bool> isCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_completedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Marks onboarding as completed so subsequent launches open the dashboard.
  static Future<void> markCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_completedKey, true);
    } catch (_) {
      // Ignore storage failures so navigation never blocks app access.
    }
  }
}
