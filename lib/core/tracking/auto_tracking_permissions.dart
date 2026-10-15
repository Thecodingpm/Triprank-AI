import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// Requests the permissions needed for hands-free trip detection.
///
/// Android deliberately asks for foreground location first. Android 11+
/// requires the user to grant "Allow all the time" from the app settings
/// screen, so this flow explains why before opening that system UI.
Future<bool> requestAutomaticTripTrackingPermissions(
  BuildContext context, {
  Future<bool> Function()? requestNotifications,
}) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF141414),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFF303030)),
      ),
      title: const Text(
        'Automatic trip detection',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      content: const Text(
        'TripRank collects location data in the background to detect when a drive starts, record its route, speed and distance, and finish the trip after you park — even when the app is closed or not in use.\n\nYou will see a notification whenever recording starts and after the trip ends. You can turn this off in Settings.',
        style: TextStyle(color: Color(0xFFC2C2C2), height: 1.5),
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
          child: const Text('Enable'),
        ),
      ],
    ),
  );
  if (accepted != true) return false;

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

  await Permission.activityRecognition.request();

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
