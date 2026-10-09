import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';

/// Minimalist automotive G-Force indicator (Porsche / Tesla cockpit style).
///
/// Visualizes clean vehicle-relative longitudinal and lateral acceleration
/// derived from Chunk 7 sensor pipeline.
class GForceIndicator extends StatelessWidget {
  final double longitudinalG;
  final double lateralG;
  final CalibrationState calibrationState;
  final double size;

  const GForceIndicator({
    super.key,
    required this.longitudinalG,
    required this.lateralG,
    this.calibrationState = CalibrationState.calibrated,
    this.size = 56.0,
  });

  @override
  Widget build(BuildContext context) {
    final isCalibrating = calibrationState == CalibrationState.calibrating;

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xCC0D111A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E2538), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Circular reticle
          SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _GForceReticlePainter(
                longitudinalG: longitudinalG,
                lateralG: lateralG,
                isCalibrating: isCalibrating,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Numeric readout
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'G-FORCE',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 2),
              if (isCalibrating)
                const Text(
                  'CALIBRATING',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFFFB800),
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'LAT ${lateralG >= 0 ? '+' : ''}${lateralG.toStringAsFixed(2)}G',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00F0FF),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'LONG ${longitudinalG >= 0 ? '+' : ''}${longitudinalG.toStringAsFixed(2)}G',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white70,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GForceReticlePainter extends CustomPainter {
  final double longitudinalG;
  final double lateralG;
  final bool isCalibrating;

  _GForceReticlePainter({
    required this.longitudinalG,
    required this.lateralG,
    required this.isCalibrating,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final ringPaint = Paint()
      ..color = const Color(0xFF283248)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final crosshairPaint = Paint()
      ..color = const Color(0xFF1E2538)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    // Outer & inner boundary rings (1.0G and 0.5G scale)
    canvas.drawCircle(center, radius - 1, ringPaint);
    canvas.drawCircle(center, (radius - 1) * 0.5, ringPaint);

    // Crosshairs
    canvas.drawLine(
      Offset(center.dx, 2),
      Offset(center.dx, size.height - 2),
      crosshairPaint,
    );
    canvas.drawLine(
      Offset(2, center.dy),
      Offset(size.width - 2, center.dy),
      crosshairPaint,
    );

    if (isCalibrating) return;

    // Position dot mapping:
    // lateralG: positive = right, negative = left
    // longitudinalG: positive = forward (up), negative = braking (down)
    const maxG = 1.0;
    final clampedLat = lateralG.clamp(-maxG, maxG);
    final clampedLong = longitudinalG.clamp(-maxG, maxG);

    final maxOffset = radius - 4;
    final dotX = center.dx + (clampedLat / maxG) * maxOffset;
    final dotY = center.dy - (clampedLong / maxG) * maxOffset;

    final dotCenter = Offset(dotX, dotY);

    // Halo
    final haloPaint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(dotCenter, 5.0, haloPaint);

    // Core dot
    final corePaint = Paint()
      ..color = const Color(0xFF00F0FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(dotCenter, 2.5, corePaint);
  }

  @override
  bool shouldRepaint(covariant _GForceReticlePainter oldDelegate) {
    return (oldDelegate.lateralG - lateralG).abs() > 0.01 ||
        (oldDelegate.longitudinalG - longitudinalG).abs() > 0.01 ||
        oldDelegate.isCalibrating != isCalibrating;
  }
}
