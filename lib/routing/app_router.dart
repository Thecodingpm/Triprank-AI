import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:trip_pulse_ai/ui/splash/splash_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/sign_in_screen.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_screen.dart';

import 'package:trip_pulse_ai/ui/analytics_screen/analytics_screen.dart';
import 'package:trip_pulse_ai/ui/gamification/gamification_hub_screen.dart';
import 'package:trip_pulse_ai/ui/profile_screen/profile_screen.dart';
import 'package:trip_pulse_ai/ui/premium_screen/premium_screen.dart';
import 'package:trip_pulse_ai/ui/trip_history_screen/trip_history_screen.dart';
import 'package:trip_pulse_ai/ui/leaderboard_screen/leaderboard_screen.dart';
import 'package:trip_pulse_ai/ui/driving_dashboard/driving_dashboard_screen.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/ui/ai_coach/ai_coach_screen.dart';
import 'package:trip_pulse_ai/ui/share_card/share_card_screen.dart';
import 'package:trip_pulse_ai/ui/notifications/notification_screen.dart';
import 'package:trip_pulse_ai/ui/avatar_selection/avatar_selection_screen.dart';
import 'package:trip_pulse_ai/ui/car_marker/car_marker_picker_screen.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/reports_screen/reports_screen.dart';
import 'package:trip_pulse_ai/ui/night_driving/night_driving_screen.dart';
import 'package:trip_pulse_ai/ui/eco_score/eco_score_screen.dart';
import 'package:trip_pulse_ai/ui/fuel_efficiency/fuel_efficiency_screen.dart';
import 'package:trip_pulse_ai/ui/improvement_plan/improvement_plan_screen.dart';
import 'package:trip_pulse_ai/ui/hud/hud_cockpit_screen.dart';
import 'package:trip_pulse_ai/ui/friends/friends_screen.dart';
import 'package:trip_pulse_ai/ui/friends/friend_profile_screen.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/ui/you/you_screen.dart';
import 'package:trip_pulse_ai/features/drive_together/presentation/drive_together_recap_screen.dart';
import 'package:trip_pulse_ai/features/trips/presentation/trip_recap_screen.dart';
import 'package:trip_pulse_ai/features/trips/presentation/trip_replay_screen.dart'
    as v2_replay;
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';

class AppRoutes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const signIn = '/signin';
  static const dashboard = '/';
  static const hud = '/hud';

  static const drivingDashboard = '/driving-dashboard';
  static const liveDrive = '/live-drive';
  static const analytics = '/analytics';
  static const challenges = '/challenges';
  static const profile = '/profile';
  static const premium = '/premium';
  static const tripHistory = '/trip-history';
  static const tripDetails = '/trip-details';
  static const tripRecap = '/trip-recap';
  static const driveTogetherRecap = '/drive-together-recap';
  static const leaderboard = '/leaderboard';
  static const aiCoach = '/ai-coach';
  static const tripReplay = '/trip-replay';
  static const shareCard = '/share-card';
  static const notifications = '/notifications';
  static const avatarSelection = '/avatar-selection';
  static const carMarker = '/car-marker';
  static const reports = '/reports';
  static const nightDriving = '/night-driving';
  static const ecoScore = '/eco-score';
  static const fuelEfficiency = '/fuel-efficiency';
  static const improvementPlan = '/improvement-plan';
  static const friends = '/friends';
  static const friendProfile = '/friend-profile';
  static const you = '/you';
}

// Protected routes that require completed setup
const _protectedRoutes = {
  AppRoutes.dashboard,

  AppRoutes.liveDrive,
  AppRoutes.drivingDashboard,
  AppRoutes.analytics,
  AppRoutes.challenges,
  AppRoutes.profile,
  AppRoutes.premium,
  AppRoutes.tripHistory,
  AppRoutes.tripDetails,
  AppRoutes.tripRecap,
  AppRoutes.driveTogetherRecap,
  AppRoutes.leaderboard,
  AppRoutes.aiCoach,
  AppRoutes.tripReplay,
  AppRoutes.shareCard,
  AppRoutes.notifications,
  AppRoutes.avatarSelection,
  AppRoutes.carMarker,
  AppRoutes.hud,
  AppRoutes.friends,
  AppRoutes.friendProfile,
  AppRoutes.you,
};

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter createAppRouter({
  List<NavigatorObserver>? observers,
  String initialLocation = AppRoutes.splash,
}) => GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: initialLocation,
  // AppLinks owns incoming universal/app links. Without this, GoRouter also
  // tries to render the full https:// invite URI and briefly shows its
  // "Page Not Found" screen before the invite coordinator can redeem it.
  overridePlatformDefaultLocation: true,
  observers:
      observers ??
      () {
        try {
          if (Firebase.apps.isNotEmpty) {
            return [
              FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
            ];
          }
        } catch (_) {}
        return <NavigatorObserver>[];
      }(),
  redirect: (context, state) async {
    // Always allow splash, onboarding, and sign-in through
    final loc = state.matchedLocation;
    if (loc == AppRoutes.splash ||
        loc == AppRoutes.onboarding ||
        loc == AppRoutes.signIn) {
      return null;
    }
    // Check if any protected path is being accessed
    final isProtected = _protectedRoutes.any((r) => loc.startsWith(r));
    if (!isProtected) return null;
    // Fast path: check local prefs
    final profileService = UserProfileService();
    bool setupDone = await profileService.isSetupDone();
    // Slow path: SharedPrefs wiped — try Firestore restore
    if (!setupDone) {
      setupDone = await profileService.restoreSessionIfNeeded();
    }
    if (!setupDone) return AppRoutes.onboarding;
    return null;
  },
  routes: [
    GoRoute(
      path: AppRoutes.splash,
      pageBuilder: (context, state) => CustomTransitionPage(
        child: const SplashScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    ),
    GoRoute(
      path: AppRoutes.onboarding,
      pageBuilder: (context, state) => CustomTransitionPage(
        child: const OnboardingScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    ),
    GoRoute(
      path: AppRoutes.signIn,
      pageBuilder: (context, state) => CustomTransitionPage(
        child: const SignInScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    ),

    // ── Persistent 4-Tab Navigation Shell ──
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainNavigationShell(navigationShell: navigationShell);
      },
      branches: [
        // BRANCH 0: Dashboard (DASH)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.dashboard,
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),

        // BRANCH 1: Friends (FRIENDS)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.friends,
              builder: (context, state) => const FriendsScreen(),
            ),
          ],
        ),

        // BRANCH 2: Leaderboard (RANK)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.leaderboard,
              builder: (context, state) => const LeaderboardScreen(),
            ),
          ],
        ),

        // BRANCH 3: Analytics / Stats (STATS)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.analytics,
              builder: (context, state) => const AnalyticsScreen(),
            ),
          ],
        ),
      ],
    ),

    // ── Fullscreen & Standalone Routes (Root Navigator) ──
    GoRoute(
      path: AppRoutes.tripHistory,
      builder: (context, state) => const TripHistoryScreen(),
    ),
    GoRoute(
      path: AppRoutes.you,
      builder: (context, state) => const YouScreen(),
    ),
    GoRoute(
      path: AppRoutes.liveDrive,
      builder: (context, state) => const LiveDriveScreen(),
    ),
    GoRoute(
      path: AppRoutes.drivingDashboard,
      builder: (context, state) => const LiveDriveScreen(),
    ),
    GoRoute(
      path: AppRoutes.challenges,
      builder: (context, state) => const GamificationHubScreen(),
    ),
    GoRoute(
      path: AppRoutes.profile,
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return ProfileScreen(openLinkDialog: extra?['openLinkDialog'] == true);
      },
    ),
    GoRoute(
      path: AppRoutes.premium,
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return PremiumScreen(
          fromOnboarding: extra?['fromOnboarding'] == true,
          feature: extra?['feature'] as String?,
        );
      },
    ),
    GoRoute(
      path: '/dashboard',
      redirect: (context, state) => AppRoutes.dashboard,
    ),
    GoRoute(
      path: '${AppRoutes.friendProfile}/:friendUid',
      builder: (context, state) {
        final friendUid = state.pathParameters['friendUid']!;
        final initialFriend = state.extra as FriendProfile?;
        return FriendProfileScreen(
          friendUid: friendUid,
          initialFriend: initialFriend,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.friendProfile,
      builder: (context, state) {
        final friendUid =
            state.uri.queryParameters['friendUid'] ??
            (state.extra is String ? state.extra as String : '');
        final initialFriend = state.extra is FriendProfile
            ? state.extra as FriendProfile
            : null;
        return FriendProfileScreen(
          friendUid: friendUid,
          initialFriend: initialFriend,
        );
      },
    ),
    GoRoute(
      path: '${AppRoutes.tripRecap}/:tripId',
      builder: (context, state) {
        final tripId = state.pathParameters['tripId']!;
        final trip = state.extra as Trip?;
        return TripRecapScreen(tripId: tripId, initialTrip: trip);
      },
    ),
    GoRoute(
      path: '${AppRoutes.driveTogetherRecap}/:sessionId',
      builder: (context, state) {
        final sessionId = state.pathParameters['sessionId']!;
        return DriveTogetherRecapScreen(sessionId: sessionId);
      },
    ),
    GoRoute(
      path: AppRoutes.driveTogetherRecap,
      builder: (context, state) {
        final sessionId =
            state.extra as String? ??
            state.uri.queryParameters['sessionId'] ??
            '';
        return DriveTogetherRecapScreen(sessionId: sessionId);
      },
    ),
    GoRoute(
      path: '${AppRoutes.tripDetails}/:tripId',
      builder: (context, state) {
        final tripId = state.pathParameters['tripId']!;
        final trip = state.extra as Trip?;
        return TripRecapScreen(tripId: tripId, initialTrip: trip);
      },
    ),
    GoRoute(
      path: AppRoutes.aiCoach,
      builder: (context, state) => const AiCoachScreen(),
    ),
    GoRoute(
      path: '${AppRoutes.tripReplay}/:tripId',
      builder: (context, state) {
        final tripId = state.pathParameters['tripId']!;
        return v2_replay.TripReplayScreen(tripId: tripId);
      },
    ),
    GoRoute(
      path: AppRoutes.shareCard,
      builder: (context, state) {
        final extra = (state.extra as Map<String, dynamic>?) ?? {};
        return ShareCardScreen(
          analytics: extra['analytics'],
          tripName: extra['tripName'],
          tripDate: extra['tripDate'],
          route: extra['route'],
        );
      },
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (context, state) => const NotificationScreen(),
    ),
    GoRoute(
      path: AppRoutes.avatarSelection,
      builder: (context, state) => const AvatarSelectionScreen(),
    ),
    GoRoute(
      path: AppRoutes.carMarker,
      builder: (context, state) => const CarMarkerPickerScreen(),
    ),
    GoRoute(
      path: AppRoutes.reports,
      builder: (context, state) => const ReportsScreen(),
    ),
    GoRoute(
      path: AppRoutes.nightDriving,
      builder: (context, state) => const NightDrivingScreen(),
    ),
    GoRoute(
      path: AppRoutes.ecoScore,
      builder: (context, state) => const EcoScoreScreen(),
    ),
    GoRoute(
      path: AppRoutes.fuelEfficiency,
      builder: (context, state) => const FuelEfficiencyScreen(),
    ),
    GoRoute(
      path: AppRoutes.improvementPlan,
      builder: (context, state) => const ImprovementPlanScreen(),
    ),
    GoRoute(
      path: AppRoutes.hud,
      pageBuilder: (context, state) => CustomTransitionPage(
        child: const HudCockpitScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 250),
      ),
    ),
  ],
);
