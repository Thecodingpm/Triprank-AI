import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/firebase_options.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/services/carplay/carplay_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/friends/ghost_mode_provider.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/friends/friend_invite_link_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';

import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/drive_detection_coordinator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase. Do not swallow init failures because auth depends on it.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Reject requests from copied or scripted clients once enforcement is
  // enabled in Firebase. Debug providers keep local development and widget
  // testing usable; release builds use the platform attestation services.
  if (!kIsWeb) {
    await FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
      appleProvider: kDebugMode
          ? AppleProvider.debug
          : AppleProvider.appAttestWithDeviceCheckFallback,
    );
  }

  // Route Flutter + platform-level crashes to Crashlytics. Disabled in debug
  // builds so local dev errors don't pollute real crash data.
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
    !kDebugMode,
  );

  await FirebaseAnalytics.instance.logAppOpen();

  // Lock to portrait orientation
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Edge-to-edge transparent system overlay
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const ProviderScope(child: TripPulseApp()));
}

class TripPulseApp extends ConsumerStatefulWidget {
  const TripPulseApp({super.key});

  @override
  ConsumerState<TripPulseApp> createState() => _TripPulseAppState();
}

class _TripPulseAppState extends ConsumerState<TripPulseApp> {
  late final GoRouter _router;
  late final FriendPresenceLifecycleController _presenceLifecycle;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  FriendInviteLinkService? _friendInviteLinks;
  SocialLocationSample? _latestSocialLocation;

  void _syncFriendPresence() {
    final recording = ref.read(tripRecordingProvider);
    final isRecording = recording.status == RecordingState.recording;
    final ghostMode = ref.read(ghostModeProvider);
    final location = _latestSocialLocation;
    _presenceLifecycle.update(
      // Ghost Mode overrides active recording: reusing the existing
      // recording-gated publish/clear path means toggling it mid-trip
      // correctly clears any already-published presence, the same way
      // stopping the trip does.
      isActivelyRecording: isRecording && !ghostMode,
      latitude: location?.latitude,
      longitude: location?.longitude,
      heading: location?.heading,
      speedKmh: location?.speedKmh,
    );
  }

  @override
  void initState() {
    super.initState();
    _router = createAppRouter();
    final friendService = ref.read(friendServiceProvider);
    _presenceLifecycle = FriendPresenceLifecycleController(
      publish: friendService.publishPresence,
      clear: friendService.clearPresence,
    );
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    // Initialize notifications
    final notificationService = ref.read(notificationServiceProvider);
    await notificationService.initialize();

    // Initialize CarPlay bridge (sets up method channel listener)
    ref.read(carPlayServiceProvider);

    // Eagerly boot RevenueCat so entitlement status is ready before any paywall
    ref.read(revenueCatServiceProvider);

    // Upgrade the persisted Firebase account to the current versioned schema.
    // This is merge-only and keeps every existing profile and trip field.
    try {
      await ref.read(userProfileServiceProvider).ensureAccountDocument();
    } catch (error) {
      debugPrint('Account schema sync deferred: $error');
    }

    // Remove a location document left by an interrupted or terminated drive.
    // Active recording will publish a fresh presence on its next GPS point.
    try {
      await ref.read(friendServiceProvider).clearPresence();
    } catch (error) {
      debugPrint('Stale friend presence cleanup deferred: $error');
    }

    _friendInviteLinks = FriendInviteLinkService(
      friendService: ref.read(friendServiceProvider),
      profileService: ref.read(userProfileServiceProvider),
    );
    await _friendInviteLinks!.start(
      onResult: (connected, message) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (connected) _router.go(AppRoutes.friends);
          _messengerKey.currentState?.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: connected
                  ? const Color(0xFF163A2F)
                  : const Color(0xFF3A2020),
              content: Text(message),
            ),
          );
        });
      },
    );

    // Eagerly boot AutoDriveDetector for hands-free speed detection (legacy path).
    // The DriveDetectionCoordinator may suspend it if the native flag is on.
    ref.read(autoDriveDetectorProvider);

    // Chunk 4: Boot the coordinator that decides native vs. legacy detection.
    ref.read(driveDetectionCoordinatorProvider);
  }

  @override
  void dispose() {
    _presenceLifecycle.clear();
    _friendInviteLinks?.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep temporary lobby/active membership restored across navigation and
    // app restarts without creating another session or location publisher.
    ref.watch(activeDriveTogetherSessionProvider);
    ref.listen<TripRecordingState>(
      tripRecordingProvider,
      (_, _) => _syncFriendPresence(),
    );
    ref.listen<AsyncValue<SocialLocationState>>(socialLocationProvider, (
      _,
      next,
    ) {
      _latestSocialLocation = next.valueOrNull?.sample;
      _syncFriendPresence();
    });
    ref.listen<bool>(ghostModeProvider, (_, _) => _syncFriendPresence());
    ref.listen<PremiumState>(premiumServiceProvider, (previous, next) {
      if (previous?.isPremium != next.isPremium) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _router.refresh();
        });
      }
    });
    return MaterialApp.router(
      title: 'TripRank',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      scaffoldMessengerKey: _messengerKey,
      routerConfig: _router,
    );
  }
}
