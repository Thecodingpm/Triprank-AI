import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

/// Detects user's location and maps it to city/state/country/region.
class LocationRegionService {
  /// Request permission and get current GPS position.
  /// Returns null if permission denied or location unavailable.
  Future<Position?> getCurrentPosition() async {
    try {
      // Check current permission status
      LocationPermission permission = await Geolocator.checkPermission();

      // If denied (but not permanently), request it
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      // If permanently denied, nothing we can do without going to Settings
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Returns true if location is permanently denied (user must go to Settings).
  Future<bool> isPermissionPermanentlyDenied() async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.deniedForever;
  }

  /// Open the device Settings app so user can re-enable location.
  Future<void> openSettings() => Geolocator.openAppSettings();

  /// Reverse geocode coordinates to placemark data.
  Future<LocationData?> detectLocation() async {
    final position = await getCurrentPosition();
    if (position == null) return null;

    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isEmpty) return null;

      final place = placemarks.first;
      final country = place.country ?? '';
      final countryCode = (place.isoCountryCode ?? '').toUpperCase();
      final region = _countryToRegion(countryCode);

      return LocationData(
        city: place.locality ?? place.subAdministrativeArea ?? '',
        state: place.administrativeArea ?? '',
        country: country,
        countryCode: countryCode,
        region: region,
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } catch (_) {
      return null;
    }
  }

  /// Map ISO country code → region.
  static String _countryToRegion(String code) {
    // South Asia
    if ({'PK', 'IN', 'BD', 'LK', 'NP', 'BT', 'MV', 'AF'}.contains(code)) {
      return 'South Asia';
    }
    // Middle East
    if ({
      'SA',
      'AE',
      'QA',
      'KW',
      'BH',
      'OM',
      'IQ',
      'IR',
      'JO',
      'LB',
      'SY',
      'YE',
      'IL',
      'PS',
      'TR',
    }.contains(code)) {
      return 'Middle East';
    }
    // Southeast Asia
    if ({
      'MY',
      'SG',
      'ID',
      'TH',
      'VN',
      'PH',
      'MM',
      'KH',
      'LA',
      'BN',
      'TL',
    }.contains(code)) {
      return 'Southeast Asia';
    }
    // East Asia
    if ({'CN', 'JP', 'KR', 'KP', 'TW', 'MN', 'HK', 'MO'}.contains(code)) {
      return 'East Asia';
    }
    // Central Asia
    if ({'KZ', 'UZ', 'TM', 'TJ', 'KG'}.contains(code)) {
      return 'Central Asia';
    }
    // Western Europe
    if ({
      'GB',
      'FR',
      'DE',
      'NL',
      'BE',
      'LU',
      'CH',
      'AT',
      'IE',
      'MC',
      'LI',
    }.contains(code)) {
      return 'Western Europe';
    }
    // Southern Europe
    if ({
      'ES',
      'PT',
      'IT',
      'GR',
      'MT',
      'HR',
      'SI',
      'BA',
      'RS',
      'ME',
      'MK',
      'AL',
      'CY',
      'AD',
      'SM',
      'VA',
    }.contains(code)) {
      return 'Southern Europe';
    }
    // Northern Europe
    if ({'SE', 'NO', 'DK', 'FI', 'IS', 'EE', 'LV', 'LT'}.contains(code)) {
      return 'Northern Europe';
    }
    // Eastern Europe
    if ({
      'PL',
      'CZ',
      'SK',
      'HU',
      'RO',
      'BG',
      'UA',
      'BY',
      'MD',
      'RU',
    }.contains(code)) {
      return 'Eastern Europe';
    }
    // North America
    if ({'US', 'CA', 'MX'}.contains(code)) {
      return 'North America';
    }
    // Central America & Caribbean
    if ({
      'GT',
      'BZ',
      'SV',
      'HN',
      'NI',
      'CR',
      'PA',
      'CU',
      'JM',
      'HT',
      'DO',
      'TT',
      'BB',
      'BS',
      'AG',
      'KN',
      'LC',
      'VC',
      'GD',
      'DM',
    }.contains(code)) {
      return 'Central America';
    }
    // South America
    if ({
      'BR',
      'AR',
      'CO',
      'CL',
      'PE',
      'VE',
      'EC',
      'BO',
      'PY',
      'UY',
      'GY',
      'SR',
    }.contains(code)) {
      return 'South America';
    }
    // North Africa
    if ({'EG', 'LY', 'TN', 'DZ', 'MA', 'SD', 'SS'}.contains(code)) {
      return 'North Africa';
    }
    // Sub-Saharan Africa
    if ({
      'NG',
      'KE',
      'ZA',
      'GH',
      'TZ',
      'ET',
      'UG',
      'RW',
      'SN',
      'CM',
      'CI',
      'AO',
      'MZ',
      'MG',
      'ZW',
      'BW',
      'NA',
      'ZM',
    }.contains(code)) {
      return 'Sub-Saharan Africa';
    }
    // Oceania
    if ({'AU', 'NZ', 'FJ', 'PG', 'WS', 'TO', 'VU'}.contains(code)) {
      return 'Oceania';
    }
    return 'Global';
  }

  /// Get continent from region.
  static String regionToContinent(String region) {
    if (region.contains('Asia')) return 'Asia';
    if (region.contains('Europe')) return 'Europe';
    if (region.contains('America')) return 'Americas';
    if (region.contains('Africa')) return 'Africa';
    if (region == 'Oceania') return 'Oceania';
    if (region == 'Middle East') return 'Asia';
    return 'Global';
  }
}

class LocationData {
  final String city;
  final String state;
  final String country;
  final String countryCode;
  final String region;
  final double latitude;
  final double longitude;

  const LocationData({
    required this.city,
    required this.state,
    required this.country,
    required this.countryCode,
    required this.region,
    required this.latitude,
    required this.longitude,
  });
}
