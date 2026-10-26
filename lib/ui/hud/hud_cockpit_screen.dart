import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart' as perm;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/speedometer/viewmodel/speedometer_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';

/// Available Cockpit HUD Color Themes
enum HudTheme {
  mono('Mono Gray', Color(0xFFAAAAAA), Color(0x33AAAAAA), false),
  amber('Amber Gold', Color(0xFFFFB800), Color(0x33FFB800), false),
  cyan('Cyber Cyan', Color(0xFF00E5FF), Color(0x3300E5FF), true),
  red('Track Red', Color(0xFFFF3D00), Color(0x33FF3D00), true),
  white('Ghost White', Color(0xFFEEEEEE), Color(0x33FFFFFF), true);

  final String label;
  final Color primary;
  final Color glow;
  final bool isPro;

  const HudTheme(this.label, this.primary, this.glow, this.isPro);
}

/// Windshield Cockpit HUD (Heads-Up Display)
/// Designed for OLED power efficiency (pure #000000 blacks) and zero-glare
/// projection onto car windshield glass at night.
class HudCockpitScreen extends ConsumerStatefulWidget {
  const HudCockpitScreen({super.key});

  @override
  ConsumerState<HudCockpitScreen> createState() => _HudCockpitScreenState();
}

class _HudCockpitScreenState extends ConsumerState<HudCockpitScreen>
    with SingleTickerProviderStateMixin {
  bool _isMirrored = false;
  HudTheme _currentTheme = HudTheme.mono;
  double _lateralGForce = 0.0;
  StreamSubscription<UserAccelerometerEvent>? _accelSub;

  // Speed alert threshold (km/h) - default 100 km/h
  final double _speedAlertThresholdKmh = 100.0;

  @override
  void initState() {
    super.initState();
    _initAccelerometer();
  }

  void _initAccelerometer() {
    try {
      _accelSub =
          userAccelerometerEventStream(
            samplingPeriod: const Duration(milliseconds: 100),
          ).listen((event) {
            if (!mounted) return;
            // Lateral acceleration along X axis normalized to standard gravity (9.80665 m/s^2)
            final g = (event.x / 9.80665).clamp(-2.0, 2.0);
            // Exponential smoothing for cockpit gauge stability
            setState(() {
              _lateralGForce = (_lateralGForce * 0.7) + (g * 0.3);
            });
          });
    } catch (_) {
      // Graceful fallback if sensors are unavailable
    }
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    super.dispose();
  }

  void _toggleMirror() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isMirrored = !_isMirrored;
    });

    if (_isMirrored) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.flip_to_front_rounded,
                color: Colors.white54,
                size: 16,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Mirror active · Place flat on dashboard · Tap to exit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1A1A1A),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF333333), width: 1),
          ),
        ),
      );
    }
  }

  void _selectTheme(HudTheme theme) {
    HapticFeedback.lightImpact();
    final isPremium = ref.read(premiumServiceProvider).isPremium;
    if (theme.isPro && !isPremium) {
      context.push(AppRoutes.premium);
      return;
    }
    setState(() {
      _currentTheme = theme;
    });
  }

  String _getCompassHeading(double degrees) {
    final normalized = (degrees % 360 + 360) % 360;
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final index = ((normalized + 22.5) / 45).floor() % 8;
    return directions[index];
  }

  @override
  Widget build(BuildContext context) {
    final speedometer = ref.watch(speedometerProvider);
    final recording = ref.watch(tripRecordingProvider);
    final unit = ref.watch(unitProvider);

    // Speed resolution: prefer active recording speed, fallback to live speedometer
    final rawSpeedKmh = recording.status == RecordingState.recording
        ? recording.currentSpeedKmh
        : speedometer.currentSpeedKmh;

    final displaySpeed = unit.speed(rawSpeedKmh);
    final speedInt = displaySpeed.round().clamp(0, 999);
    final isOverspeed = rawSpeedKmh > _speedAlertThresholdKmh;

    final isPro = ref
        .watch(premiumServiceProvider)
        .hasFeature(PremiumFeature.cockpitHud);

    if (!isPro) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              // Top Back button / Title
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.dashboard);
                        }
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF222222)),
                        ),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white54,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'COCKPIT HUD',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                            color: Colors.white.withValues(alpha: 0.35),
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Windshield Projection & Telemetry',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Clean HUD Paywall Gate (matching Rank's clean Tesla arc style)
              const Expanded(child: _HudGate()),

              // Global App Bottom Nav
              _buildBottomNav(),
            ],
          ),
        ),
      );
    }

    final activeColor = isOverspeed
        ? const Color(0xFFFF1744)
        : _currentTheme.primary;

    return Scaffold(
      // True pure OLED black for zero-glare reflection
      backgroundColor: Colors.black,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: SafeArea(
          child: Column(
            children: [
              // Top Cockpit Bar (Hidden in Mirror Mode for clean windshield optics)
              if (!_isMirrored) _buildTopControls(unit),

              // Main Cockpit Telemetry Surface
              Expanded(
                child: GestureDetector(
                  onTap: _isMirrored ? _toggleMirror : null,
                  behavior: HitTestBehavior.opaque,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform(
                        alignment: Alignment.center,
                        transform: _isMirrored
                            ? Matrix4.diagonal3Values(-1.0, 1.0, 1.0)
                            : Matrix4.identity(),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isLandscape =
                                constraints.maxWidth > constraints.maxHeight;
                            return isLandscape
                                ? _buildLandscapeCockpit(
                                    speedInt: speedInt,
                                    rawSpeedKmh: rawSpeedKmh,
                                    unitLabel: unit.speedLabel,
                                    activeColor: activeColor,
                                    speedometer: speedometer,
                                    recording: recording,
                                    unit: unit,
                                    isMirrored: _isMirrored,
                                  )
                                : _buildPortraitCockpit(
                                    speedInt: speedInt,
                                    rawSpeedKmh: rawSpeedKmh,
                                    unitLabel: unit.speedLabel,
                                    activeColor: activeColor,
                                    speedometer: speedometer,
                                    recording: recording,
                                    unit: unit,
                                    isMirrored: _isMirrored,
                                  );
                          },
                        ),
                      ),

                      // Floating indicator in Mirror Mode so user knows mode & how to exit
                      if (_isMirrored)
                        Positioned(
                          bottom: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC111111),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF2E2E2E),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.touch_app_rounded,
                                  color: Colors.white38,
                                  size: 14,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Tap anywhere to exit mirror',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Bottom HUD Action Bar
              if (!_isMirrored) _buildBottomBar(),

              // Global App Bottom Nav Bar
              if (!_isMirrored) _buildBottomNav(),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top Controls ──
  Widget _buildTopControls(UnitState unit) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Screen Title / Status + Guide Trigger
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _currentTheme.primary,
                  boxShadow: [
                    BoxShadow(
                      color: _currentTheme.primary.withValues(alpha: 0.6),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'COCKPIT HUD',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 8),
              // Setup Guide button
              GestureDetector(
                onTap: _showHudGuideModal,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x22FFB800),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x66FFB800)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.help_outline_rounded,
                        color: Color(0xFFFFB800),
                        size: 12,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'GUIDE',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFFFFB800),
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Theme / Unit Selector Pill
          Row(
            children: [
              // Unit toggle button (KM/H <-> MPH)
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  ref.read(unitProvider.notifier).toggle();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF262626)),
                  ),
                  child: Text(
                    unit.speedLabel,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: _currentTheme.primary,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Theme palette picker trigger
              GestureDetector(
                onTap: _showThemeModal,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF262626)),
                  ),
                  child: Icon(
                    Icons.palette_outlined,
                    size: 16,
                    color: _currentTheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Portrait Layout (Clean Supercar Cockpit) ──
  Widget _buildPortraitCockpit({
    required int speedInt,
    required double rawSpeedKmh,
    required String unitLabel,
    required Color activeColor,
    required SpeedometerState speedometer,
    required TripRecordingState recording,
    required UnitState unit,
    required bool isMirrored,
  }) {
    final heading = _getCompassHeading(speedometer.heading);
    final bearingDeg = speedometer.heading.round().clamp(0, 359);
    final speedPercent = (rawSpeedKmh / 160.0).clamp(0.0, 1.0);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(flex: 1),

        // Dynamic G-Force Cornering Indicator
        _GForceMeter(gForce: _lateralGForce, accentColor: activeColor),

        const SizedBox(height: 14),

        // Center Cockpit with Sweeping Speed Arc & Brackets
        Center(
          child: SizedBox(
            width: 290,
            height: 240,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Curved Sweeping Speedometer Arc with Ticks & Numbers
                CustomPaint(
                  size: const Size(290, 240),
                  painter: _SpeedArcPainter(
                    speedPercent: speedPercent,
                    color: activeColor,
                  ),
                ),

                // Center Speed Digits & Units
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$speedInt',
                        style: GoogleFonts.chivo(
                          fontSize: 115,
                          fontWeight: FontWeight.w900,
                          color: activeColor,
                          letterSpacing: -4,
                          height: 0.95,
                          shadows: [
                            Shadow(
                              color: activeColor.withValues(alpha: 0.6),
                              blurRadius: 36,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          unitLabel,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3.5,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Speed Limit Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black,
                            border: Border.all(
                              color: activeColor.withValues(alpha: 0.8),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            '${_speedAlertThresholdKmh.toInt()}',
                            style: GoogleFonts.chivo(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: activeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const Spacer(flex: 1),

        // Flight Telemetry Strip
        // In Mirror mode: pure floating hologram without background box.
        // In Normal mode: dark rounded card.
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isMirrored ? Colors.transparent : const Color(0xFF0D0D0D),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isMirrored
                  ? activeColor.withValues(alpha: 0.25)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // Compass Heading
              _TelemetryItem(
                label: 'HEADING',
                value: '$heading ${bearingDeg.toString().padLeft(3, '0')}°',
                icon: Icons.navigation_rounded,
                color: activeColor,
              ),
              Container(width: 1, height: 28, color: const Color(0xFF222222)),

              // Altitude
              _TelemetryItem(
                label: 'ALTITUDE',
                value: '${speedometer.altitude.round()} m',
                icon: Icons.terrain_rounded,
                color: activeColor,
              ),
              Container(width: 1, height: 28, color: const Color(0xFF222222)),

              // Trip Distance
              _TelemetryItem(
                label: 'DISTANCE',
                value: unit.formatDistance(recording.totalDistanceKm),
                icon: Icons.route_rounded,
                color: activeColor,
              ),
            ],
          ),
        ),

        const Spacer(flex: 1),
      ],
    );
  }

  // ── Landscape Layout (For horizontal car dashboard mounts) ──
  Widget _buildLandscapeCockpit({
    required int speedInt,
    required double rawSpeedKmh,
    required String unitLabel,
    required Color activeColor,
    required SpeedometerState speedometer,
    required TripRecordingState recording,
    required UnitState unit,
    required bool isMirrored,
  }) {
    final heading = _getCompassHeading(speedometer.heading);
    final bearingDeg = speedometer.heading.round().clamp(0, 359);
    final speedPercent = (rawSpeedKmh / 160.0).clamp(0.0, 1.0);

    return Row(
      children: [
        // Left: Lateral G-Force Gauge
        Expanded(
          flex: 4,
          child: Center(
            child: _GForceMeter(
              gForce: _lateralGForce,
              accentColor: activeColor,
            ),
          ),
        ),

        // Center: Giant Speedometer with Speed Arc
        Expanded(
          flex: 6,
          child: Center(
            child: SizedBox(
              width: 330,
              height: 250,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(330, 250),
                    painter: _SpeedArcPainter(
                      speedPercent: speedPercent,
                      color: activeColor,
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$speedInt',
                          style: GoogleFonts.chivo(
                            fontSize: 140,
                            fontWeight: FontWeight.w900,
                            color: activeColor,
                            letterSpacing: -5,
                            height: 0.95,
                            shadows: [
                              Shadow(
                                color: activeColor.withValues(alpha: 0.6),
                                blurRadius: 40,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            unitLabel,
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4.0,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black,
                              border: Border.all(
                                color: activeColor.withValues(alpha: 0.8),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              '${_speedAlertThresholdKmh.toInt()}',
                              style: GoogleFonts.chivo(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: activeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),

        // Right: Telemetry Column
        Expanded(
          flex: 4,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TelemetryItem(
                label: 'COMPASS',
                value: '$heading ${bearingDeg.toString().padLeft(3, '0')}°',
                icon: Icons.navigation_rounded,
                color: activeColor,
              ),
              const SizedBox(height: 16),
              _TelemetryItem(
                label: 'ALTITUDE',
                value: '${speedometer.altitude.round()} m',
                icon: Icons.terrain_rounded,
                color: activeColor,
              ),
              const SizedBox(height: 16),
              _TelemetryItem(
                label: 'DISTANCE',
                value: unit.formatDistance(recording.totalDistanceKm),
                icon: Icons.route_rounded,
                color: activeColor,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Bottom Action Button (Start Trip + Mirror Toggle + Guide link) ──
  Widget _buildBottomBar() {
    final recording = ref.watch(tripRecordingProvider);
    final isPaused = recording.status == RecordingState.paused;
    final isActive =
        recording.status != RecordingState.idle &&
        recording.status != RecordingState.saving;

    // Format elapsed time as MM:SS
    String formatElapsed(Duration d) {
      final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Trip Recording Button ──
          GestureDetector(
            onTap: () async {
              if (isActive) {
                await ref.read(tripRecordingProvider.notifier).stopTrip();
              } else {
                final locStatus = await Geolocator.checkPermission();
                if (locStatus == LocationPermission.denied ||
                    locStatus == LocationPermission.deniedForever) {
                  final permStatus = await perm.Permission.locationWhenInUse
                      .request();
                  if (!permStatus.isGranted) return;
                }
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                final agreed = await showBackgroundLocationDisclosure(context);
                if (!mounted) return;
                if (agreed) {
                  ref.read(tripRecordingProvider.notifier).startTrip();
                }
              }
            },
            child: Container(
              width: double.infinity,
              height: 50,
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFF1A0A0A)
                    : const Color(0xFF0A1A0A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive
                      ? const Color(0xFFFF3D3D).withValues(alpha: 0.7)
                      : const Color(0xFF3DFF6E).withValues(alpha: 0.7),
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isActive ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    color: isActive
                        ? const Color(0xFFFF3D3D)
                        : const Color(0xFF3DFF6E),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isActive
                        ? 'STOP TRIP  ${formatElapsed(recording.elapsed)}'
                        : 'START TRIP',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: isActive
                          ? const Color(0xFFFF3D3D)
                          : const Color(0xFF3DFF6E),
                    ),
                  ),
                  if (isPaused) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Text(
                        'PAUSED',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: Colors.orange,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          // ── Guide link + Mirror Button row ──
          Row(
            children: [
              // Guide link (compact)
              GestureDetector(
                onTap: _showHudGuideModal,
                child: Container(
                  height: 50,
                  width: 50,
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF222222)),
                  ),
                  child: const Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF888888),
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Mirror Button (takes remaining width)
              Expanded(
                child: GestureDetector(
                  onTap: _toggleMirror,
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: const Color(0xFF121212),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _currentTheme.primary.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.flip_to_front_rounded,
                          color: _currentTheme.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'WINDSHIELD MIRROR',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                            color: _currentTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Bottom Navigation Bar (DASH, DATA, RANK, HUD) ──
  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(top: BorderSide(color: Color(0xFF1E1E1E), width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _NavItem(
                icon: Icons.speed_rounded,
                label: 'DASH',
                active: false,
                onTap: () => context.go(AppRoutes.dashboard),
              ),
              _NavItem(
                icon: Icons.bar_chart_rounded,
                label: 'DATA',
                active: false,
                onTap: () => context.go(AppRoutes.analytics),
              ),
              _NavItem(
                icon: Icons.emoji_events_rounded,
                label: 'RANK',
                active: false,
                onTap: () => context.go(AppRoutes.leaderboard),
              ),
              _NavItem(
                icon: Icons.view_in_ar_rounded,
                label: 'HUD',
                active: true,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── HUD Setup & Alignment Guide Modal ──
  void _showHudGuideModal() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: Color(0xFF262626)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle Bar
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'WINDSHIELD HUD GUIDE',
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                              color: const Color(0xFFFFB800),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Turn your car windshield into a supercar cockpit',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF1C1C1C),
                            border: Border.all(color: const Color(0xFF2E2E2E)),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── Visual Car Dashboard Schematic ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFFFB800).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      children: [
                        CustomPaint(
                          size: const Size(double.infinity, 120),
                          painter: _CarDashboardSchematicPainter(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Phone lies FLAT on dashboard surface → Screen shines UP → Reflection floats on glass',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFFFB800),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── Step-by-Step Instructions ──
                  _GuideStepItem(
                    stepNumber: '1',
                    icon: Icons.nightlight_round,
                    title: 'When to Use: Night & Dark Tunnels',
                    description:
                        'The windshield acts like a mirror only when it is dark outside. During daytime, use a normal phone mount holder instead.',
                  ),
                  const SizedBox(height: 14),

                  _GuideStepItem(
                    stepNumber: '2',
                    icon: Icons.screen_rotation_rounded,
                    title: 'Where to Place: Flat on Dashboard',
                    description:
                        'Lay your phone completely flat on the dashboard rubber pad directly beneath your front windshield glass, with screen pointing straight UP.',
                  ),
                  const SizedBox(height: 14),

                  _GuideStepItem(
                    stepNumber: '3',
                    icon: Icons.brightness_high_rounded,
                    title: 'Screen Brightness: Set to 100%',
                    description:
                        'Slide your phone brightness to maximum for the sharpest, most vibrant amber hologram projection on the windshield glass.',
                  ),
                  const SizedBox(height: 14),

                  _GuideStepItem(
                    stepNumber: '4',
                    icon: Icons.flip_rounded,
                    title: 'Why Text Looks Reversed on Phone',
                    description:
                        'The app mirrors the digits backwards on your phone screen so that when it bounces off the windshield glass, the reflection flips it into 100% normal, readable speed.',
                  ),

                  const SizedBox(height: 24),

                  // Action Button
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      if (!_isMirrored) _toggleMirror();
                    },
                    child: Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB800),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFFFB800,
                            ).withValues(alpha: 0.3),
                            blurRadius: 18,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.flip_to_front_rounded,
                            color: Colors.black,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'ACTIVATE WINDSHIELD MIRROR NOW',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── Theme Picker Modal ──
  void _showThemeModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0xFF222222)),
      ),
      builder: (context) {
        final isPro = ref.watch(premiumServiceProvider).isPremium;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'COCKPIT THEMES',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: Colors.white,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white38,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ...HudTheme.values.map((theme) {
                final isSelected = _currentTheme == theme;
                return GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    _selectTheme(theme);
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? theme.primary.withValues(alpha: 0.12)
                          : const Color(0xFF161616),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? theme.primary
                            : const Color(0xFF262626),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: theme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white38),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          theme.label,
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        if (theme.isPro && !isPro)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFB800),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'PRO',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                              ),
                            ),
                          )
                        else if (isSelected)
                          Icon(
                            Icons.check_rounded,
                            color: theme.primary,
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

// ── Guide Step Card Widget ──
class _GuideStepItem extends StatelessWidget {
  final String stepNumber;
  final IconData icon;
  final String title;
  final String description;

  const _GuideStepItem({
    required this.stepNumber,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF242424)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF222222),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFFFB800).withValues(alpha: 0.6),
              ),
            ),
            child: Center(
              child: Icon(icon, color: const Color(0xFFFFB800), size: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Car Dashboard & Windshield Schematic Painter ──
class _CarDashboardSchematicPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Car Front Windshield Glass (Diagonal Line at 45 degree angle)
    final glassPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.7)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    final pGlassStart = Offset(w * 0.15, h * 0.95);
    final pGlassEnd = Offset(w * 0.75, h * 0.1);
    canvas.drawLine(pGlassStart, pGlassEnd, glassPaint);

    // Glass Label
    final textPainter = TextPainter(
      text: TextSpan(
        text: 'WINDSHIELD GLASS',
        style: GoogleFonts.inter(
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF00E5FF),
          letterSpacing: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, Offset(w * 0.52, h * 0.12));

    // 2. Dashboard Surface (Horizontal Line at bottom)
    final dashPaint = Paint()
      ..color = Colors.white38
      ..strokeWidth = 3.0;

    canvas.drawLine(
      Offset(w * 0.1, h * 0.95),
      Offset(w * 0.95, h * 0.95),
      dashPaint,
    );

    // 3. Smartphone lying flat on dashboard
    final phonePaint = Paint()
      ..color = const Color(0xFF2A2A2A)
      ..style = PaintingStyle.fill;
    final phoneBorder = Paint()
      ..color = const Color(0xFFFFB800)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.35, h * 0.86, w * 0.28, 12),
      const Radius.circular(3),
    );
    canvas.drawRRect(phoneRect, phonePaint);
    canvas.drawRRect(phoneRect, phoneBorder);

    // Phone Screen Glowing UP
    final rayPaint = Paint()
      ..color = const Color(0xFFFFB800).withValues(alpha: 0.5)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    // Upward light projection rays
    canvas.drawLine(
      Offset(w * 0.42, h * 0.85),
      Offset(w * 0.45, h * 0.52),
      rayPaint,
    );
    canvas.drawLine(
      Offset(w * 0.50, h * 0.85),
      Offset(w * 0.53, h * 0.42),
      rayPaint,
    );

    // Floating Speed Hologram on Windshield Glass
    final speedPainter = TextPainter(
      text: TextSpan(
        text: '78 KM/H',
        style: GoogleFonts.chivo(
          fontSize: 14,
          fontWeight: FontWeight.w900,
          color: const Color(0xFFFFB800),
          shadows: [const Shadow(color: Color(0xFFFFB800), blurRadius: 10)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    speedPainter.paint(canvas, Offset(w * 0.46, h * 0.36));

    // Driver Eye / Sight Line
    final eyePaint = Paint()
      ..color = Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(w * 0.88, h * 0.42),
      Offset(w * 0.58, h * 0.42),
      eyePaint,
    );

    final eyeLabel = TextPainter(
      text: TextSpan(
        text: 'DRIVER EYE',
        style: GoogleFonts.inter(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          color: Colors.white60,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    eyeLabel.paint(canvas, Offset(w * 0.78, h * 0.48));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Curved Sweeping Speedometer Arc Painter ──
class _SpeedArcPainter extends CustomPainter {
  final double speedPercent; // 0.0 to 1.0
  final Color color;

  _SpeedArcPainter({required this.speedPercent, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 10);
    final radius = size.width / 2 - 14;

    const startAngle = 135 * (math.pi / 180); // Bottom-left
    const sweepTotal = 270 * (math.pi / 180); // 270 degree sweep

    // 1. Background Track Arc
    final bgPaint = Paint()
      ..color = const Color(0xFF191919)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepTotal,
      false,
      bgPaint,
    );

    // 2. Active Speed Filled Arc
    if (speedPercent > 0.01) {
      final activePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3);

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepTotal * speedPercent,
        false,
        activePaint,
      );

      // Arc Head Indicator Pip
      final currentAngle = startAngle + (sweepTotal * speedPercent);
      final pipX = center.dx + radius * math.cos(currentAngle);
      final pipY = center.dy + radius * math.sin(currentAngle);

      final pipPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(pipX, pipY), 4.5, pipPaint);
    }

    // 3. Segmented Tick Marks (every 30 degrees)
    final tickPaint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1.5;

    for (int i = 0; i <= 9; i++) {
      final tickAngle = startAngle + (sweepTotal * (i / 9.0));
      final outerX = center.dx + (radius + 6) * math.cos(tickAngle);
      final outerY = center.dy + (radius + 6) * math.sin(tickAngle);
      final innerX = center.dx + (radius - 2) * math.cos(tickAngle);
      final innerY = center.dy + (radius - 2) * math.sin(tickAngle);
      canvas.drawLine(
        Offset(innerX, innerY),
        Offset(outerX, outerY),
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedArcPainter oldDelegate) {
    return oldDelegate.speedPercent != speedPercent ||
        oldDelegate.color != color;
  }
}

// ── Telemetry Stats Item ──
class _TelemetryItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _TelemetryItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: Colors.white38),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: Colors.white38,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

// ── Dynamic Lateral G-Force Visualizer ──
class _GForceMeter extends StatelessWidget {
  final double gForce;
  final Color accentColor;

  const _GForceMeter({required this.gForce, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final absG = gForce.abs();
    final direction = gForce > 0.05
        ? 'RIGHT'
        : gForce < -0.05
        ? 'LEFT'
        : 'CENTER';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'LATERAL G-FORCE: ${absG.toStringAsFixed(2)} G $direction',
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 220,
          height: 12,
          child: CustomPaint(
            painter: _GForceBarPainter(
              gForce: gForce,
              accentColor: accentColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _GForceBarPainter extends CustomPainter {
  final double gForce;
  final Color accentColor;

  _GForceBarPainter({required this.gForce, required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final midX = size.width / 2;
    final midY = size.height / 2;

    // Track baseline
    final trackPaint = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), trackPaint);

    // Center origin pip
    final pipPaint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 2.0;
    canvas.drawLine(Offset(midX, 0), Offset(midX, size.height), pipPaint);

    // Active G-Force fill bar
    final normalized = (gForce.clamp(-1.0, 1.0));
    final barLength = normalized * (size.width / 2);

    final activePaint = Paint()
      ..color = accentColor
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2);

    canvas.drawLine(
      Offset(midX, midY),
      Offset(midX + barLength, midY),
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GForceBarPainter oldDelegate) {
    return oldDelegate.gForce != gForce ||
        oldDelegate.accentColor != accentColor;
  }
}

// ── Nav Bar Item ──
class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: active ? const Color(0xFFFFB800) : Colors.white38,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                color: active ? const Color(0xFFFFB800) : Colors.white38,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── HUD Gate (Tesla × Cockpit Aesthetic) ──────────────────────────────────────

class _HudGate extends ConsumerStatefulWidget {
  const _HudGate();

  @override
  ConsumerState<_HudGate> createState() => _HudGateState();
}

class _HudGateState extends ConsumerState<_HudGate>
    with SingleTickerProviderStateMixin {
  String _selectedPlan = 'yearly';
  late AnimationController _ctrl;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rc = ref.watch(revenueCatServiceProvider);

    ref.listen<RevenueCatState>(revenueCatServiceProvider, (prev, next) {
      if (prev == null) return;
      if (!prev.isPremium && next.isPremium) {
        showAppSuccessDialog(
          context,
          title: 'Pro Unlocked! 🎉',
          message: 'Cockpit HUD & Windshield Mode are now yours.',
        );
      }
      if (prev.isLoading &&
          !next.isLoading &&
          !next.isPremium &&
          next.status == RCStatus.error) {
        showAppToast(
          context,
          message: next.errorMessage ?? 'Purchase could not be completed',
          icon: Icons.error_outline_rounded,
          iconColor: const Color(0xFFFF4757),
        );
      }
      if (next.status == RCStatus.pending && prev.status != RCStatus.pending) {
        showAppToast(
          context,
          message:
              next.errorMessage ??
              'Your payment is processing — Pro unlocks automatically once it clears.',
          icon: Icons.hourglass_top_rounded,
          iconColor: const Color(0xFFFFB800),
        );
      }
    });

    return FadeTransition(
      opacity: _fade,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(28, 8, 28, 48),
        child: Column(
          children: [
            // ── Arc hero ──
            SizedBox(
              width: 200,
              height: 170,
              child: CustomPaint(
                painter: _HudGateArcPainter(),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF00E5FF,
                            ).withValues(alpha: 0.2),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.view_in_ar_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── Sub-label ──
            Text(
              'TRIPRANK PRO · COCKPIT HUD',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
            const SizedBox(height: 18),

            // ── Headline ──
            const Text(
              'Turn Your Windshield Into a Cockpit',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.1,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Zero-glare night projection. Real-time G-force telemetry.\nOLED pure-black optics.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.38),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),

            // ── Feature list ──
            _buildFeatureList(),
            const SizedBox(height: 24),

            // ── Plan selector ──
            _buildPlanSelector(),
            const SizedBox(height: 16),

            // ── CTA ──
            _buildCTA(rc),
            const SizedBox(height: 14),

            // ── Fine print ──
            Text(
              'Cancel anytime in ${defaultTargetPlatform == TargetPlatform.iOS ? 'the App Store' : 'Google Play'}  ·  Restore purchases',
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.2),
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureList() {
    const features = [
      (
        Icons.view_in_ar_rounded,
        'Windshield Mirror Mode',
        'Inverted display projects crisp HUD on windshield at night',
      ),
      (
        Icons.speed_rounded,
        'G-Force & Telemetry',
        'Live lateral cornering dynamics & precision pitch telemetry',
      ),
      (
        Icons.palette_rounded,
        'Zero-Glare OLED Themes',
        'Track Red, Cyber Cyan & Amber Gold anti-glare night optics',
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0D),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF222222)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < features.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF282828)),
                      color: const Color(0xFF111111),
                    ),
                    child: Icon(
                      features[i].$1,
                      color: Colors.white60,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          features[i].$2,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          features[i].$3,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.check_rounded,
                    color: Colors.white54,
                    size: 18,
                  ),
                ],
              ),
            ),
            if (i < features.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.05),
                indent: 16,
                endIndent: 16,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanSelector() {
    final pkgs = ref.read(revenueCatServiceProvider.notifier).packages;
    final monthlyPkg = pkgs?.monthly;
    final yearlyPkg = pkgs?.yearly;
    final lifetimePkg = pkgs?.lifetime;

    final rawMonthly = monthlyPkg?.storeProduct.priceString ?? r'$4.99';
    final rawYearly = yearlyPkg?.storeProduct.priceString ?? r'$49.99';
    final rawLifetime = lifetimePkg?.storeProduct.priceString ?? r'$99.99';

    final monthlyPrice = _cleanPrice(rawMonthly);
    final yearlyPrice = _cleanPrice(rawYearly);
    final lifetimePrice = _cleanPrice(rawLifetime);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _HudGatePlanTile(
                label: 'MONTHLY',
                price: monthlyPrice,
                sub: 'per month',
                isSelected: _selectedPlan == 'monthly',
                onTap: () => setState(() => _selectedPlan = 'monthly'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _HudGatePlanTile(
                label: 'YEARLY',
                price: yearlyPrice,
                sub: 'billed annually ($yearlyPrice/yr)',
                badge: '🔥 SAVE 58%',
                isSelected: _selectedPlan == 'yearly',
                onTap: () => setState(() => _selectedPlan = 'yearly'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _HudGatePlanTile(
          label: 'LIFETIME ACCESS',
          price: lifetimePrice,
          sub: 'one-time purchase · pay once, keep forever',
          badge: '👑 VIP PASS',
          badgeColor: const Color(0xFFFFB800),
          isFullWidth: true,
          isSelected: _selectedPlan == 'lifetime',
          onTap: () => setState(() => _selectedPlan = 'lifetime'),
        ),
      ],
    );
  }

  String _cleanPrice(String price) {
    return price.replaceAll(RegExp(r'[\.,]00?(?!\d)'), '');
  }

  Widget _buildCTA(RevenueCatState rc) {
    final isLifetime = _selectedPlan == 'lifetime';
    final ctaText = isLifetime
        ? 'GET LIFETIME ACCESS  →'
        : (_selectedPlan == 'yearly'
              ? 'UNLOCK YEARLY PRO  →'
              : 'GET MONTHLY PRO  →');

    return GestureDetector(
      onTap: rc.isLoading
          ? null
          : () async {
              final pkgs = ref
                  .read(revenueCatServiceProvider.notifier)
                  .packages;
              final pkg = _selectedPlan == 'monthly'
                  ? pkgs?.monthly
                  : (_selectedPlan == 'lifetime'
                        ? pkgs?.lifetime
                        : pkgs?.yearly);
              if (pkg != null) {
                await ref
                    .read(revenueCatServiceProvider.notifier)
                    .purchasePackage(pkg);
              } else {
                context.push(AppRoutes.premium);
              }
            },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: isLifetime ? const Color(0xFFFFB800) : Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Center(
          child: rc.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black,
                  ),
                )
              : Text(
                  ctaText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: Colors.black,
                  ),
                ),
        ),
      ),
    );
  }
}

// ── Arc painter ───────────────────────────────────────────────────────────────

class _HudGateArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.62);
    final radius = size.width * 0.43;
    const startAngle = math.pi * 1.15;
    const sweepAngle = math.pi * 0.7;

    // glow
    final glowPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      glowPaint,
    );

    // main arc
    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ── Plan tile ─────────────────────────────────────────────────────────────────

class _HudGatePlanTile extends StatelessWidget {
  final String label;
  final String price;
  final String sub;
  final String? badge;
  final Color? badgeColor;
  final bool isFullWidth;
  final bool isSelected;
  final VoidCallback onTap;

  const _HudGatePlanTile({
    required this.label,
    required this.price,
    required this.sub,
    this.badge,
    this.badgeColor,
    this.isFullWidth = false,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBadgeColor = badgeColor ?? Colors.white24;
    final effectiveTextColor = badgeColor ?? Colors.white54;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: isFullWidth ? double.infinity : null,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? (badgeColor != null
                    ? badgeColor!.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.05))
              : const Color(0xFF0D0D0D),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected
                ? (badgeColor ?? Colors.white)
                : const Color(0xFF333333),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  border: Border.all(color: effectiveBadgeColor),
                  borderRadius: BorderRadius.circular(2),
                  color: badgeColor?.withValues(alpha: 0.12),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: effectiveTextColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                color: isSelected ? Colors.white : Colors.white30,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                price,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: isSelected ? Colors.white : Colors.white54,
                  height: 1,
                ),
              ),
            ),
            Text(
              sub,
              style: TextStyle(
                fontSize: 10,
                color: isSelected ? Colors.white38 : Colors.white24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
