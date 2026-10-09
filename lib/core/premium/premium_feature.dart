import 'package:flutter/material.dart';

enum PremiumFeature {
  unlimitedTripHistory,
  aiCoachReports,
  advancedAnalytics,
  tripReplay,
  customShareCards,
  leaderboardAccess,
  detailedEventBreakdown,
  weeklyMonthlyReports,
  nightDrivingAnalytics,
  fuelEfficiencyAnalysis,
  ecoDrivingScore,
  personalizedImprovementPlan,
  exportTripPdf,
  driverBattles,
  cockpitHud,
}

class PremiumFeatureInfo {
  final PremiumFeature feature;
  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;

  const PremiumFeatureInfo({
    required this.feature,
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColor,
  });
}

const premiumFeatureData = <PremiumFeature, PremiumFeatureInfo>{
  PremiumFeature.unlimitedTripHistory: PremiumFeatureInfo(
    feature: PremiumFeature.unlimitedTripHistory,
    title: 'Unlimited Trip History',
    description: 'Keep all your trip data forever. Free tier stores 30 days.',
    icon: Icons.history,
    accentColor: Color(0xFF7C6FF7),
  ),
  PremiumFeature.aiCoachReports: PremiumFeatureInfo(
    feature: PremiumFeature.aiCoachReports,
    title: 'AI Coach Reports',
    description:
        'Personalized coaching plans and deep-dive driving improvement reports.',
    icon: Icons.smart_toy,
    accentColor: Color(0xFF26D9D1),
  ),
  PremiumFeature.advancedAnalytics: PremiumFeatureInfo(
    feature: PremiumFeature.advancedAnalytics,
    title: 'Advanced Analytics',
    description:
        'Deep dive into your driving patterns with detailed charts and insights.',
    icon: Icons.analytics,
    accentColor: Color(0xFFFF85A2),
  ),
  PremiumFeature.tripReplay: PremiumFeatureInfo(
    feature: PremiumFeature.tripReplay,
    title: 'Trip Replay',
    description: 'Replay your trips on the map with speed and event overlays.',
    icon: Icons.replay,
    accentColor: Color(0xFF2ED8A3),
  ),
  PremiumFeature.customShareCards: PremiumFeatureInfo(
    feature: PremiumFeature.customShareCards,
    title: 'Custom Share Cards',
    description:
        'Create beautiful shareable trip cards with custom themes and branding.',
    icon: Icons.share,
    accentColor: Color(0xFFFFD166),
  ),
  PremiumFeature.leaderboardAccess: PremiumFeatureInfo(
    feature: PremiumFeature.leaderboardAccess,
    title: 'Leaderboards Access',
    description:
        'Access regional and global leaderboards with advanced filters.',
    icon: Icons.leaderboard,
    accentColor: Color(0xFFFF7B7B),
  ),
  PremiumFeature.detailedEventBreakdown: PremiumFeatureInfo(
    feature: PremiumFeature.detailedEventBreakdown,
    title: 'Detailed Event Breakdown',
    description:
        'See every driving event on a timeline with location and intensity details.',
    icon: Icons.timeline,
    accentColor: Color(0xFF7C6FF7),
  ),
  PremiumFeature.weeklyMonthlyReports: PremiumFeatureInfo(
    feature: PremiumFeature.weeklyMonthlyReports,
    title: 'Weekly & Monthly Reports',
    description:
        'Comprehensive driving reports with trends, comparisons, and insights.',
    icon: Icons.calendar_month,
    accentColor: Color(0xFF26D9D1),
  ),

  PremiumFeature.nightDrivingAnalytics: PremiumFeatureInfo(
    feature: PremiumFeature.nightDrivingAnalytics,
    title: 'Night Driving Analytics',
    description:
        'Analyze how your driving changes at night vs daytime with dedicated scores.',
    icon: Icons.nightlight_round,
    accentColor: Color(0xFF2ED8A3),
  ),
  PremiumFeature.fuelEfficiencyAnalysis: PremiumFeatureInfo(
    feature: PremiumFeature.fuelEfficiencyAnalysis,
    title: 'Fuel Efficiency Analysis',
    description: 'Track estimated fuel consumption trends and get saving tips.',
    icon: Icons.local_gas_station,
    accentColor: Color(0xFFFFD166),
  ),
  PremiumFeature.ecoDrivingScore: PremiumFeatureInfo(
    feature: PremiumFeature.ecoDrivingScore,
    title: 'Eco Driving Score',
    description:
        'Dedicated eco-friendliness score based on acceleration, speed, and idle patterns.',
    icon: Icons.eco,
    accentColor: Color(0xFF2ED8A3),
  ),
  PremiumFeature.personalizedImprovementPlan: PremiumFeatureInfo(
    feature: PremiumFeature.personalizedImprovementPlan,
    title: 'Improvement Plan',
    description:
        'AI-generated personalized driving improvement plan based on your patterns.',
    icon: Icons.trending_up,
    accentColor: Color(0xFF7C6FF7),
  ),
  PremiumFeature.exportTripPdf: PremiumFeatureInfo(
    feature: PremiumFeature.exportTripPdf,
    title: 'Export PDF Reports',
    description: 'Export trip data and analytics as professional PDF reports.',
    icon: Icons.picture_as_pdf,
    accentColor: Color(0xFFFF85A2),
  ),
  PremiumFeature.driverBattles: PremiumFeatureInfo(
    feature: PremiumFeature.driverBattles,
    title: '1v1 Driver Battles',
    description:
        'Unlimited 1v1 telemetry challenges and head-to-head ghost comparisons.',
    icon: Icons.sports_motorsports,
    accentColor: Color(0xFFFFB800),
  ),
  PremiumFeature.cockpitHud: PremiumFeatureInfo(
    feature: PremiumFeature.cockpitHud,
    title: 'Cockpit HUD',
    description:
        'Project your live speed onto your windshield glass. Real-time speedometer, G-force, heading and trip recording — right in your line of sight.',
    icon: Icons.view_in_ar_rounded,
    accentColor: Color(0xFFFFB800),
  ),
};
