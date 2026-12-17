import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/drive_detection_coordinator.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';

/// Runs the full automatic-trip-detection opt-in: the permission requests,
/// then persisting the result to [AutoDriveDetector]. Shared by onboarding
/// and the post-first-trip prompt so both go through the exact same flow.
Future<bool> enableAutomaticTrips(BuildContext context, WidgetRef ref) async {
  final enabled = await requestAutomaticTripTrackingPermissions(
    context,
    requestNotifications: () =>
        ref.read(notificationServiceProvider).requestPermission(),
  );
  await ref.read(autoDriveDetectorProvider).setEnabled(enabled);
  // Picks up the native, survives-termination detector when the capability
  // is available — without this, opting in from onboarding only reaches
  // the GPS-polling fallback (which stops working once the app is fully
  // closed) until the next cold start.
  await ref.read(driveDetectionCoordinatorProvider).refresh();
  return enabled;
}

/// Requests the permissions needed for hands-free trip detection.
///
/// Android deliberately asks for foreground location first. Android 11+
/// requires the user to grant "Allow all the time" from the app settings
/// screen, so this flow explains why before opening that system UI.
Future<bool> requestAutomaticTripTrackingPermissions(
  BuildContext context, {
  Future<bool> Function()? requestNotifications,
}) async {
  // No custom pre-permission dialog here by design — the onboarding
  // screen's own copy already explains what this does, so tapping "Enable
  // automatic trips" goes straight into the real system prompts instead of
  // making the user click through an extra app-drawn dialog first.
  var foreground = await Permission.locationWhenInUse.status;
  if (!foreground.isGranted) {
    foreground = await Permission.locationWhenInUse.request();
  }
  if (!foreground.isGranted) return false;

  // Notifications communicate recording state without asking the driver to
  // reopen the app. A denial does not invalidate ordinary manual recording.
  final notificationsGranted = requestNotifications != null
      ? await requestNotifications()
      : (await Permission.notification.request()).isGranted;
  if (!notificationsGranted) {
    if (!context.mounted) return false;
    final openSettings = await _permissionSettingsDialog(
      context,
      title: 'Allow notifications',
      message:
          'TripRank uses notifications to tell you when automatic recording starts and when your trip finishes. Enable Notifications in Settings to use automatic trips.',
    );
    if (openSettings) await openAppSettings();
    return false;
  }

  if (!Platform.isAndroid) {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    var always = await Permission.locationAlways.status;
    if (!always.isGranted &&
        !always.isPermanentlyDenied &&
        !always.isRestricted) {
      always = await Permission.locationAlways.request();
    }
    if (!always.isGranted) {
      if (!context.mounted) return false;
      final openSettings = await _permissionSettingsDialog(
        context,
        title: 'Allow location all the time',
        message:
            'Open Settings → Location and choose “Always” so TripRank can detect a drive when the app is in the background.',
      );
      if (openSettings) await openAppSettings();
      return false;
    }

    await Future<void>.delayed(const Duration(milliseconds: 350));
    var motion = await Permission.sensors.status;
    if (!motion.isGranted &&
        !motion.isPermanentlyDenied &&
        !motion.isRestricted) {
      motion = await Permission.sensors.request();
    }
    if (!motion.isGranted) {
      if (!context.mounted) return false;
      final openSettings = await _permissionSettingsDialog(
        context,
        title: 'Allow Motion & Fitness',
        message:
            'TripRank uses motion activity to distinguish driving from walking. Enable Motion & Fitness in Settings to use automatic trips.',
      );
      if (openSettings) await openAppSettings();
      return false;
    }
    return true;
  }

  var activity = await Permission.activityRecognition.status;
  if (!activity.isGranted) {
    activity = await Permission.activityRecognition.request();
  }
  if (!activity.isGranted) {
    if (!context.mounted) return false;
    final openSettings = await _permissionSettingsDialog(
      context,
      title: 'Allow Physical Activity',
      message:
          'TripRank uses physical activity recognition to tell driving apart from walking in the background. Enable Physical Activity in Settings to use automatic trips.',
    );
    if (openSettings) await openAppSettings();
    if (!(await Permission.activityRecognition.status).isGranted) {
      return false;
    }
  }

  var background = await Permission.locationAlways.status;
  if (!background.isGranted) {
    background = await Permission.locationAlways.request();
  }
  if (background.isGranted) return true;

  if (!context.mounted) return false;
  final openSettings = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF141414),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFF303030)),
      ),
      title: const Text(
        'Allow background location',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      content: const Text(
        'In Android settings, open Permissions → Location and choose “Allow all the time”. Then return to TripRank.',
        style: TextStyle(color: Color(0xFFC2C2C2), height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text(
            'Cancel',
            style: TextStyle(color: Color(0xFFAAAAAA)),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
  if (openSettings == true) await openAppSettings();
  return (await Permission.locationAlways.status).isGranted;
}

Future<bool> _permissionSettingsDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF141414),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFF303030)),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(color: Color(0xFFC2C2C2), height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Not now',
              style: TextStyle(color: Color(0xFFAAAAAA)),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> hasAutomaticTripTrackingPermissions() async {
  final background = await Permission.locationAlways.status;
  if (!background.isGranted) return false;
  final notifications = await Permission.notification.status;
  if (!notifications.isGranted) return false;
  if (Platform.isAndroid) {
    final activity = await Permission.activityRecognition.status;
    return activity.isGranted;
  }
  final motion = await Permission.sensors.status;
  return motion.isGranted;
}

/// Returns human-readable missing permissions for background auto-detection
/// so Settings can clearly show whether background/closed detection is ready.
Future<List<String>> missingAutomaticTripPermissions() async {
  final missing = <String>[];
  final background = await Permission.locationAlways.status;
  if (!background.isGranted) {
    missing.add(Platform.isAndroid ? 'Allow all the time' : 'Always Location');
  }
  if (Platform.isAndroid) {
    if (!(await Permission.activityRecognition.status).isGranted) {
      missing.add('Physical Activity');
    }
  } else {
    if (!(await Permission.sensors.status).isGranted) {
      missing.add('Motion & Fitness');
    }
  }
  if (!(await Permission.notification.status).isGranted) {
    missing.add('Notifications');
  }
  return missing;
}
