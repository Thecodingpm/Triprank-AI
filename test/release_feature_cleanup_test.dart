import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';

void main() {
  test('Release no longer bundles the health Bluetooth plugin', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('flutter_blue_plus')),
    );
  });

  test('Platform declarations have no health or Bluetooth capabilities', () {
    final android = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final ios = File('ios/Runner/Info.plist').readAsStringSync();
    expect(android, isNot(contains('android.permission.BLUETOOTH')));
    expect(ios, isNot(contains('NSHealth')));
    expect(ios, isNot(contains('NSBluetooth')));
    expect(ios, isNot(contains('bluetooth-central')));
    expect(android, contains('ACCESS_FINE_LOCATION'));
    expect(android, contains('ACTIVITY_RECOGNITION'));
  });

  test('Premium catalogue no longer advertises SOS or crash detection', () {
    for (final info in premiumFeatureData.values) {
      expect(info.title.toLowerCase(), isNot(contains('crash')));
      expect(info.title.toLowerCase(), isNot(contains('sos')));
    }
  });
}
