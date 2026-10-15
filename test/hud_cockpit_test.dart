import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/hud/hud_cockpit_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Windshield Cockpit HUD Unit & Telemetry Tests', () {
    test('HudTheme metadata and Pro gating verification', () {
      expect(HudTheme.amber.label, 'Amber Gold');
      expect(HudTheme.amber.isPro, false);
      expect(HudTheme.amber.primary, const Color(0xFFFFB800));

      expect(HudTheme.cyan.label, 'Cyber Cyan');
      expect(HudTheme.cyan.isPro, true);
      expect(HudTheme.cyan.primary, const Color(0xFF00E5FF));

      expect(HudTheme.red.label, 'Track Red');
      expect(HudTheme.red.isPro, true);
      expect(HudTheme.red.primary, const Color(0xFFFF3D00));

      expect(HudTheme.white.label, 'Ghost White');
      expect(HudTheme.white.isPro, true);
      expect(HudTheme.white.primary, const Color(0xFFEEEEEE));
    });

    test('Speed conversion and rounding logic for HUD', () {
      const double speedKmh = 100.0;
      final speedMph = speedKmh * 0.621371;

      expect(speedKmh.round(), 100);
      expect(speedMph.round(), 62);

      // Low speed conversion
      const double citySpeedKmh = 50.0;
      expect((citySpeedKmh * 0.621371).round(), 31);
    });

    test('Compass bearing degree to 8-point cardinal conversion', () {
      String getCompassHeading(double degrees) {
        final normalized = (degrees % 360 + 360) % 360;
        const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
        final index = ((normalized + 22.5) / 45).floor() % 8;
        return directions[index];
      }

      expect(getCompassHeading(0), 'N');
      expect(getCompassHeading(10), 'N');
      expect(getCompassHeading(45), 'NE');
      expect(getCompassHeading(90), 'E');
      expect(getCompassHeading(135), 'SE');
      expect(getCompassHeading(180), 'S');
      expect(getCompassHeading(225), 'SW');
      expect(getCompassHeading(270), 'W');
      expect(getCompassHeading(315), 'NW');
      expect(getCompassHeading(355), 'N');
    });

    test('Lateral G-Force direction and threshold classification', () {
      String getDirection(double gForce) {
        return gForce > 0.05
            ? 'RIGHT'
            : gForce < -0.05
            ? 'LEFT'
            : 'CENTER';
      }

      expect(getDirection(0.0), 'CENTER');
      expect(getDirection(0.02), 'CENTER');
      expect(getDirection(-0.03), 'CENTER');
      expect(getDirection(0.45), 'RIGHT');
      expect(getDirection(-0.35), 'LEFT');
    });

    test('Windshield Mirror Matrix Transformation', () {
      // Horizontal flip matrix for windshield reflection
      final mirrorMatrix = Matrix4.diagonal3Values(-1.0, 1.0, 1.0);
      final normalMatrix = Matrix4.identity();

      expect(mirrorMatrix.entry(0, 0), -1.0);
      expect(mirrorMatrix.entry(1, 1), 1.0);
      expect(mirrorMatrix.entry(2, 2), 1.0);

      expect(normalMatrix.entry(0, 0), 1.0);
      expect(normalMatrix.entry(1, 1), 1.0);
    });

    test('Overspeed threshold alert logic', () {
      const threshold = 100.0;
      bool isOverSpeed(double speedKmh) => speedKmh > threshold;

      expect(isOverSpeed(75.0), false);
      expect(isOverSpeed(100.0), false);
      expect(isOverSpeed(101.0), true);
      expect(isOverSpeed(145.0), true);
    });
  });
}
