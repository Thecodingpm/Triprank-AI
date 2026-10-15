import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UnitState & UnitNotifier Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Metric defaults', () {
      const state = UnitState();
      expect(state.isMetric, isTrue);
      expect(state.isImperial, isFalse);
      expect(state.speedLabel, 'KM/H');
      expect(state.speedLabelLower, 'km/h');
      expect(state.distanceLabel, 'KM');
      expect(state.distanceLabelLower, 'km');

      expect(state.speed(100.0), 100.0);
      expect(state.distance(10.0), 10.0);
      expect(state.formatSpeed(100.0), '100 KM/H');
      expect(state.formatDistance(10.0), '10.0 km');
    });

    test('Imperial conversion', () {
      const state = UnitState(system: UnitSystem.imperial);
      expect(state.isMetric, isFalse);
      expect(state.isImperial, isTrue);
      expect(state.speedLabel, 'MPH');
      expect(state.speedLabelLower, 'mph');
      expect(state.distanceLabel, 'MI');
      expect(state.distanceLabelLower, 'mi');

      expect(state.speed(100.0), closeTo(62.137, 0.01));
      expect(state.distance(10.0), closeTo(6.2137, 0.01));
      expect(state.formatSpeed(100.0), '62 MPH');
      expect(state.formatDistance(10.0), '6.2 mi');
    });

    test('Toggle between metric and imperial', () async {
      final notifier = UnitNotifier();
      expect(notifier.state.isMetric, isTrue);

      await notifier.toggle();
      expect(notifier.state.isImperial, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('settings_units'), 'Imperial');

      await notifier.toggle();
      expect(notifier.state.isMetric, isTrue);
      expect(prefs.getString('settings_units'), 'Metric');
    });
  });
}
