import 'package:flutter/material.dart';

/// Minimalist GPS status indicator.
///
/// Avoids technical meters while cleanly reporting status:
/// Good GPS / Weak GPS / Searching.
class GpsQualityIndicator extends StatelessWidget {
  final double? accuracyMeters;
  final bool hasGpsFix;

  const GpsQualityIndicator({
    super.key,
    this.accuracyMeters,
    this.hasGpsFix = true,
  });

  @override
  Widget build(BuildContext context) {
    Color dotColor;
    String text;

    if (!hasGpsFix || accuracyMeters == null) {
      dotColor = const Color(0xFF6B7280);
      text = 'Searching GPS';
    } else if (accuracyMeters! <= 15.0) {
      dotColor = const Color(0xFF00E676);
      text = 'Good GPS';
    } else if (accuracyMeters! <= 35.0) {
      dotColor = const Color(0xFFFF9F0A);
      text = 'Weak GPS';
    } else {
      dotColor = const Color(0xFFFF5252);
      text = 'Poor GPS';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xEE111111),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF222222), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.5),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}
