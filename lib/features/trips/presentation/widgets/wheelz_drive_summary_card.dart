import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/trip_speed_distribution.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

/// Top-left driver identity pill (avatar + overlapping car badge + handle).
class WheelzIdentityPill extends StatelessWidget {
  final String displayName;
  final String? avatarId;
  final CarMarkerOption carMarker;
  final double scale;

  const WheelzIdentityPill({
    super.key,
    required this.displayName,
    this.avatarId,
    this.carMarker = CarMarkerOption.defaultOption,
    this.scale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : 'Driver';

    return Container(
      padding: EdgeInsets.fromLTRB(5 * s, 5 * s, 12 * s, 5 * s),
      decoration: BoxDecoration(
        color: const Color(0xCC0D1016),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1 * s,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 40 * s,
            height: 32 * s,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 1 * s,
                      ),
                    ),
                    child: AvatarImage.fromId(avatarId ?? '', size: 28 * s),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _CarMiniThumb(carMarker: carMarker, size: 20 * s),
                ),
              ],
            ),
          ),
          SizedBox(width: 8 * s),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  cleanName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5 * s,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                Text(
                  'TripRank',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 10.5 * s,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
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

/// Subtle dark brand badge using the app's own speedometer glyph icon.
class WheelzBrandBadge extends StatelessWidget {
  final double scale;

  const WheelzBrandBadge({super.key, this.scale = 1.0});

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 11 * s, vertical: 6 * s),
      decoration: BoxDecoration(
        color: const Color(0xCC0D1016),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1 * s,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12 * s,
            offset: Offset(0, 4 * s),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(5 * s),
            child: Image.asset(
              'assets/icons/app_icon_glyph.png',
              width: 18 * s,
              height: 18 * s,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.speed_rounded, size: 16 * s, color: Colors.white),
            ),
          ),
          SizedBox(width: 7 * s),
          Text(
            'TripRank',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 12 * s,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2 * s,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared floating dark glass card matching Wheelz's post-drive / Story card.
///
/// Reused cleanly by both `TripRecapScreen` (`scale: 1.0`) and
/// `TripShareCard` (`scale: ~2.6` inside the 1080x1920 export canvas).
class WheelzDriveSummaryCard extends StatelessWidget {
  final Trip trip;
  final Vehicle vehicle;
  final CarMarkerOption carMarker;
  final UnitState unit;
  final String? avatarId;
  final String roleLabel;
  final double scale;
  final bool showTripTitle;

  const WheelzDriveSummaryCard({
    super.key,
    required this.trip,
    required this.vehicle,
    this.carMarker = CarMarkerOption.defaultOption,
    this.unit = const UnitState(system: UnitSystem.metric),
    this.avatarId,
    this.roleLabel = 'Driver',
    this.scale = 1.0,
    this.showTripTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final distanceKm = TripSpeedDistribution.resolvedDistanceKm(trip);
    final maxSpeedKmh = TripSpeedDistribution.resolvedMaxSpeedKmh(trip);
    final distribution = TripSpeedDistribution.compute(trip.route, unit.system);
    final vehicleLabel = TripSpeedDistribution.resolveVehicleLabel(
      vehicle: vehicle,
      carMarker: carMarker,
    );
    final tripTitle = trip.name?.trim();
    final hasCustomTitle =
        showTripTitle && tripTitle != null && tripTitle.isNotEmpty;
    final headerText = hasCustomTitle
        ? tripTitle
        : TripSpeedDistribution.formatTimestampHeader(trip.startTime);
    final subLine = hasCustomTitle
        ? '${TripSpeedDistribution.formatTimestampHeader(trip.startTime)}  ·  '
              '${unit.formatDistance(distanceKm, decimals: 1)} · '
              '${TripSpeedDistribution.compactDuration(trip.duration)}'
        : '${unit.formatDistance(distanceKm, decimals: 1)} · '
              '${TripSpeedDistribution.compactDuration(trip.duration)}';

    final tileRadius = BorderRadius.circular(16 * s);
    final tileColor = Colors.white.withValues(alpha: 0.045);
    final tileBorder = Border.all(
      color: Colors.white.withValues(alpha: 0.09),
      width: 1 * s,
    );

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 18 * s),
      decoration: BoxDecoration(
        color: const Color(0xF012141A),
        borderRadius: BorderRadius.circular(26 * s),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1 * s,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.58),
            blurRadius: 30 * s,
            offset: Offset(0, 14 * s),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Header: car thumb + title/timestamp + user avatar
          Row(
            children: [
              _CarHeaderPreview(carMarker: carMarker, scale: s),
              SizedBox(width: 14 * s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headerText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17.5 * s,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3 * s,
                      ),
                    ),
                    SizedBox(height: 3 * s),
                    Text(
                      subLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFF9CA3AF),
                        fontSize: 12 * s,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12 * s),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1.5 * s,
                  ),
                ),
                child: AvatarImage.fromId(avatarId ?? '', size: 42 * s),
              ),
            ],
          ),

          SizedBox(height: 16 * s),

          // 2. Vehicle + Role row
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 13 * s,
                    vertical: 12 * s,
                  ),
                  decoration: BoxDecoration(
                    color: tileColor,
                    borderRadius: tileRadius,
                    border: tileBorder,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.directions_car_filled_rounded,
                        size: 16 * s,
                        color: const Color(0xFF9CA3AF),
                      ),
                      SizedBox(width: 10 * s),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'VEHICLE',
                              style: TextStyle(
                                color: const Color(0xFF9CA3AF),
                                fontSize: 9.5 * s,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0 * s,
                              ),
                            ),
                            SizedBox(height: 3 * s),
                            Text(
                              vehicleLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13.5 * s,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 10 * s),
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 13 * s,
                    vertical: 12 * s,
                  ),
                  decoration: BoxDecoration(
                    color: tileColor,
                    borderRadius: tileRadius,
                    border: tileBorder,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.motion_photos_on_rounded,
                        size: 16 * s,
                        color: const Color(0xFF9CA3AF),
                      ),
                      SizedBox(width: 10 * s),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'ROLE',
                              style: TextStyle(
                                color: const Color(0xFF9CA3AF),
                                fontSize: 9.5 * s,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0 * s,
                              ),
                            ),
                            SizedBox(height: 3 * s),
                            Text(
                              roleLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13.5 * s,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          SizedBox(height: 10 * s),

          // 3. 3-column metrics strip: DISTANCE | DURATION | MAX SPEED
          Container(
            padding: EdgeInsets.symmetric(vertical: 14 * s, horizontal: 6 * s),
            decoration: BoxDecoration(
              color: tileColor,
              borderRadius: tileRadius,
              border: tileBorder,
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _MetricCell(
                      icon: Icons.route_rounded,
                      iconColor: const Color(0xFF60A5FA),
                      label: 'DISTANCE',
                      value: unit.formatDistanceValue(distanceKm),
                      unit: unit.distanceLabelLower,
                      scale: s,
                    ),
                  ),
                  VerticalDivider(
                    width: 1 * s,
                    thickness: 1 * s,
                    indent: 4 * s,
                    endIndent: 4 * s,
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                  Expanded(
                    child: _MetricCell(
                      icon: Icons.schedule_rounded,
                      iconColor: const Color(0xFFFBBF24),
                      label: 'DURATION',
                      value: TripSpeedDistribution.durationValue(trip.duration),
                      unit: TripSpeedDistribution.durationUnit(trip.duration),
                      scale: s,
                    ),
                  ),
                  VerticalDivider(
                    width: 1 * s,
                    thickness: 1 * s,
                    indent: 4 * s,
                    endIndent: 4 * s,
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                  Expanded(
                    child: _MetricCell(
                      icon: Icons.speed_rounded,
                      iconColor: const Color(0xFFF87171),
                      label: 'MAX SPEED',
                      value: unit.formatSpeedValue(maxSpeedKmh),
                      unit: unit.speedLabelLower,
                      scale: s,
                    ),
                  ),
                ],
              ),
            ),
          ),

          SizedBox(height: 10 * s),

          // 4. Speed distribution breakdown
          Container(
            padding: EdgeInsets.fromLTRB(13 * s, 13 * s, 13 * s, 13 * s),
            decoration: BoxDecoration(
              color: tileColor,
              borderRadius: tileRadius,
              border: tileBorder,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'SPEED DISTRIBUTION',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF9CA3AF),
                          fontSize: 9.5 * s,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0 * s,
                        ),
                      ),
                    ),
                    SizedBox(width: 8 * s),
                    Text(
                      distribution.unitBadge,
                      style: TextStyle(
                        color: const Color(0xFF6B7280),
                        fontSize: 9.5 * s,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8 * s,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 11 * s),
                _SpeedBar(distribution: distribution, scale: s),
                SizedBox(height: 11 * s),
                Row(
                  children: [
                    for (final bucket in distribution.buckets)
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5.5 * s,
                                  height: 5.5 * s,
                                  decoration: BoxDecoration(
                                    color: bucket.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                SizedBox(width: 3.5 * s),
                                Flexible(
                                  child: Text(
                                    bucket.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: const Color(0xFF9CA3AF),
                                      fontSize: 9 * s,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 4 * s),
                            Text(
                              '${bucket.percent}%',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5 * s,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CarHeaderPreview extends StatelessWidget {
  final CarMarkerOption carMarker;
  final double scale;

  const _CarHeaderPreview({required this.carMarker, required this.scale});

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final asset = carMarker.assetPath;
    if (asset != null && asset.isNotEmpty) {
      return SizedBox(
        width: 46 * s,
        height: 32 * s,
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _fallback(s),
        ),
      );
    }
    return _fallback(s);
  }

  Widget _fallback(double s) => Container(
    width: 40 * s,
    height: 32 * s,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10 * s),
    ),
    child: Icon(
      Icons.directions_car_rounded,
      color: Colors.white70,
      size: 20 * s,
    ),
  );
}

class _CarMiniThumb extends StatelessWidget {
  final CarMarkerOption carMarker;
  final double size;

  const _CarMiniThumb({required this.carMarker, required this.size});

  @override
  Widget build(BuildContext context) {
    final asset = carMarker.assetPath;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: const Color(0xFF151922),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: asset != null && asset.isNotEmpty
          ? Image.asset(
              asset,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(
                Icons.directions_car_rounded,
                size: size * 0.55,
                color: Colors.white,
              ),
            )
          : Icon(
              Icons.directions_car_rounded,
              size: size * 0.55,
              color: Colors.white,
            ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final double scale;

  const _MetricCell({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unit,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 6 * s),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11 * s, color: iconColor),
              SizedBox(width: 4 * s),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF9CA3AF),
                    fontSize: 9.5 * s,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8 * s,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 7 * s),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17 * s,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3 * s,
                  ),
                ),
                SizedBox(width: 3 * s),
                Text(
                  unit,
                  style: TextStyle(
                    color: const Color(0xFF9CA3AF),
                    fontSize: 11.5 * s,
                    fontWeight: FontWeight.w600,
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

class _SpeedBar extends StatelessWidget {
  final SpeedDistributionSummary distribution;
  final double scale;

  const _SpeedBar({required this.distribution, required this.scale});

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final nonZero = distribution.buckets.where((b) => b.percent > 0).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 10 * s,
        width: double.infinity,
        color: Colors.white.withValues(alpha: 0.08),
        child: nonZero.isEmpty
            ? null
            : Row(
                children: [
                  for (var i = 0; i < nonZero.length; i++) ...[
                    Expanded(
                      flex: nonZero[i].percent,
                      child: Container(color: nonZero[i].color),
                    ),
                    if (i < nonZero.length - 1)
                      Container(width: 1.5 * s, color: const Color(0xFF12141A)),
                  ],
                ],
              ),
      ),
    );
  }
}
