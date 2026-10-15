abstract final class AppConstants {
  static const String appName = 'TripPulse AI';
  static const String appVersion = '1.1.5';

  // Feature Flags
  /// Production releases: strictly false (configured before release).
  /// Development/testing builds: true by default for ongoing Drive Together physical testing.
  static const bool enableDriveTogetherEnv = bool.fromEnvironment(
    'TRIPRANK_ENABLE_DRIVE_TOGETHER',
    defaultValue: true,
  );
  static bool get driveTogetherEnabled => enableDriveTogetherEnv;

  // GPS
  static const int gpsIntervalMs = 1000;
  static const double gpsMinDistanceMeters = 5.0;
  static const double speedThresholdKmh = 5.0;
  static const double maxReasonableSpeedKmh = 250.0;

  // Sensors — Calibrated to International Automotive Telematics Standards
  static const int sensorSamplingRateMs = 100;
  static const double harshBrakingThreshold = -3.2; // m/s² (~0.33 G)
  static const double harshAccelerationThreshold = 2.8; // m/s² (~0.29 G)
  static const double sharpTurnThreshold = 3.8; // m/s² lateral (~0.39 G)
  static const double suddenStopThreshold =
      -5.0; // m/s² (~0.51 G emergency stop)
  static const double highGForceThreshold =
      0.55; // G (combined accel magnitude / 9.81)
  static const double phoneUsageGyroThreshold = 1.6; // rad/s

  // Event cooldown — minimum time between same-type events
  static const int eventCooldownMs = 2500;

  // Scoring Penalties (Deducted per event from 100 base)
  static const double perfectScore = 100.0;
  static const double harshBrakePenalty = 8.0;
  static const double harshAccelPenalty = 5.0;
  static const double sharpTurnPenalty = 6.0;
  static const double suddenStopPenalty = 12.0;
  static const double highGForcePenalty = 7.0;
  static const double speedingPenalty = 6.0;
  static const double phoneUsagePenalty = 6.0;

  // Gamification
  static const int xpPerTrip = 50;
  static const int xpPerPerfectTrip = 150;
  static const int xpPerChallenge = 100;
  static const List<int> levelThresholds = [
    0,
    100,
    300,
    600,
    1000,
    1500,
    2200,
    3000,
    4000,
    5500,
    7500,
    10000,
  ];

  // Premium — Product IDs (must match Google Play & App Store exactly)
  static const String monthlySubscriptionId = 'trippulse_premium_monthly';
  static const String yearlySubscriptionId = 'trippulse_premium_yearly';
  static const String lifetimeProductId = 'trippulse_pro_lifetime';

  // RevenueCat
  /// Get your keys from https://app.revenuecat.com → Project → API Keys
  static const String revenueCatAndroidApiKey =
      'goog_wuyvwymEOhOTFONyunBgBVKZacq';

  // TODO(release): Replace with your real iOS API key from the RevenueCat dashboard.
  // Go to https://app.revenuecat.com → Your Project → API Keys → Apple Store Connect
  // Leave empty ('') for Android-only builds; the app guards against the placeholder at init.
  static const String revenueCatIosApiKey = '';

  /// The entitlement identifier configured in RevenueCat dashboard
  static const String revenueCatEntitlement = 'pro';

  // Storage keys
  static const String hiveBoxTrips = 'trips';
  static const String hiveBoxSettings = 'settings';
  static const String hiveBoxUser = 'user';
  static const String hiveBoxAchievements = 'achievements';
}
