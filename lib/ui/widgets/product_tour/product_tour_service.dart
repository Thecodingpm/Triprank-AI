import 'package:shared_preferences/shared_preferences.dart';

class ProductTourService {
  static const String _keyCompletedTour = 'has_completed_product_tour';
  static const String _prefixFeature = 'has_seen_feature_';

  /// Returns true if the user has already completed or skipped the first-time tour.
  static Future<bool> hasCompletedTour() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyCompletedTour) ?? false;
  }

  /// Marks the first-time product tour as completed.
  static Future<void> markTourCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCompletedTour, true);
  }

  /// Checks if the user has already seen a specific new feature.
  static Future<bool> hasSeenFeature(String featureKey) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_prefixFeature$featureKey') ?? false;
  }

  /// Marks a specific new feature as seen.
  static Future<void> markFeatureSeen(String featureKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_prefixFeature$featureKey', true);
  }

  /// Resets the tour state (useful for testing or manual replay).
  static Future<void> resetTour() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyCompletedTour);
  }
}
