import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shows the Google Play required prominent disclosure for background location.
/// Returns true if the user agrees or if permission is already granted.
Future<bool> showBackgroundLocationDisclosure(BuildContext context) async {
  bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    return true; // Let the underlying service handle disabled GPS
  }

  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.always) {
    return true; // Already approved
  }

  // Check if we already showed it and they didn't explicitly deny forever
  final prefs = await SharedPreferences.getInstance();
  final hasShown = prefs.getBool('has_shown_location_disclosure') ?? false;

  if (hasShown && permission != LocationPermission.denied) {
    return true;
  }

  if (!context.mounted) return false;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF111111),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xFF222222)),
      ),
      title: const Row(
        children: [
          Icon(Icons.location_on, color: Color(0xFF4DB8FF)),
          SizedBox(width: 10),
          Text(
            'Background Location',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      content: const Text(
        'TripRank collects location data to enable automatic trip tracking, calculate your driving score, and analyze your routes even when the app is closed or not in use.\n\nThis is completely private and only used to improve your driving experience.',
        style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Decline', style: TextStyle(color: Colors.white60)),
        ),
        MaterialButton(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          onPressed: () => Navigator.pop(context, true),
          child: const Text(
            'I Understand',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  if (result == true) {
    await prefs.setBool('has_shown_location_disclosure', true);
  }

  return result ?? false;
}
