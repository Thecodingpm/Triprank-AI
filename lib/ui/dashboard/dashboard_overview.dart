import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/ui/widgets/billing_issue_banner.dart';
import 'latest_drive_route_preview.dart';
import 'zero_trip_location_preview.dart';

final dashboardTripsProvider = FutureProvider<List<Trip>>((ref) async {
  final repository = ref.watch(tripRepositoryProvider);
  // Re-run whenever a recording starts or ends so the newest saved trip shows
  // up immediately. Do NOT return an empty list while recording: the Dashboard
  // already swaps to ActiveDriveView during a drive, and an empty sentinel here
  // leaks into the idle view (via valueOrNull) as a false "no trips yet".
  ref.watch(tripRecordingProvider.select((state) => state.status));

  // The repository already returns newest-first summaries. Only hydrate the
  // newest trip's persisted GPS geometry: the Dashboard renders one route and
  // should not decode/download six routes it never displays.
  Future<List<Trip>> hydrateLatest(List<Trip> summaries) async {
    if (summaries.isEmpty) return summaries;
    final latest = await repository.getTripById(summaries.first.id);
    return [latest ?? summaries.first, ...summaries.skip(1)];
  }

  final summaries = await repository.getAllTrips(limit: 7, includeRoute: false);

  if (summaries.isEmpty) {
    // Nothing on-device yet: this could be a fresh install on an account
    // that already has history in the cloud, so it is worth the wait before
    // deciding what to show (and surfacing an error if it truly has none).
    try {
      await ref.read(accountTripSyncProvider.future);
    } catch (_) {
      if (await repository.getTripCount() == 0) rethrow;
    }
    final synced = await repository.getAllTrips(limit: 7, includeRoute: false);
    return hydrateLatest(synced);
  }

  // Trips already on-device: show them immediately instead of blocking the
  // first paint on a Firestore round trip. Cloud sync still runs, quietly,
  // and refreshes this provider once it lands — DashboardOverview watches
  // this with `skipLoadingOnReload: true`, so that refresh updates the route
  // in place instead of flashing back to the loading placeholder.
  unawaited(
    ref
        .read(accountTripSyncProvider.future)
        .then((_) => ref.invalidateSelf())
        .catchError((_) {}),
  );

  return hydrateLatest(summaries);
});

class DashboardOverview extends ConsumerWidget {
  final DriverScoreState? previewScore;
  final List<Trip>? previewTrips;
  final VoidCallback? onViewTrip;
  final bool showActions;
  final Key startKey;
  final VoidCallback onStartTrip;
  final MapProviderType? mapProvider;
  const DashboardOverview({
    super.key,
    this.previewScore,
    this.previewTrips,
    this.onViewTrip,
    this.showActions = true,
    this.mapProvider,
    required this.startKey,
    required this.onStartTrip,
  });
  static const secondary = Color(0xFFA3A3A3);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final score =
        previewScore ?? ref.watch<DriverScoreState>(driverScoreProvider);
    final units = ref.watch(unitProvider);
    final trips = previewTrips == null
        ? ref.watch(dashboardTripsProvider)
        : AsyncData<List<Trip>>(previewTrips!);
    final loadedTrips = trips.asData?.value;
    // Never replace the newest saved trip with an older trip merely because
    // the newest route is empty or malformed. Its honest fallback belongs in
    // the Latest Drive card.
    final latest = loadedTrips?.firstOrNull;
    // Cap the trend to the most recent 7 trips — a week-ish snapshot that
    // stays meaningful whether someone has 3 trips or 300, instead of
    // plotting (and labeling) every trip ever recorded.
    final scores =
        trips.asData?.value
            .take(7)
            .toList()
            .reversed
            .where((t) => t.analytics != null)
            .map((t) => t.analytics!.overallScore)
            .toList() ??
        <double>[];
    final hasTrips = score.totalTrips > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BillingIssueBanner(),
          _DashboardSummaryPager(
            distance: units.formatDistance(score.totalDistanceKm, decimals: 1),
            scorePage: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Driver score',
                  style: TextStyle(color: secondary, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: hasTrips
                                  ? score.overallScore.toStringAsFixed(0)
                                  : '0',
                              style: const TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w600,
                                height: 1.1,
                                letterSpacing: -1.5,
                              ),
                            ),
                            const TextSpan(
                              text: ' /100',
                              style: TextStyle(fontSize: 18, color: secondary),
                            ),
                          ],
                        ),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    if (scores.length >= 2)
                      SizedBox(
                        width: 132,
                        child: Column(
                          children: [
                            SizedBox(
                              height: 54,
                              width: 132,
                              child: CustomPaint(painter: _ScoreTrend(scores)),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Last ${scores.length} trips',
                              style: const TextStyle(
                                color: secondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (!hasTrips)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Your score appears after your first trip.',
                      style: TextStyle(color: secondary, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Divider(color: Color(0xFF282828), height: 1),
          const SizedBox(height: 20),
          IntrinsicHeight(
            child: Row(
              children: [
                _Metric(
                  icon: Icons.directions_car_rounded,
                  iconColor: const Color(0xFF8FA3B3),
                  value: '${score.totalTrips}',
                  unit: score.totalTrips == 1 ? 'trip' : 'trips',
                  semanticLabel:
                      '${score.totalTrips} ${score.totalTrips == 1 ? 'trip' : 'trips'}',
                ),
                const _MetricDivider(),
                _Metric(
                  icon: Icons.location_on_rounded,
                  iconColor: const Color(0xFFA99BF0),
                  value: units.formatDistanceValue(
                    score.totalDistanceKm,
                    decimals: score.totalDistanceKm < 10 ? 1 : 0,
                  ),
                  unit: units.distanceLabelLower,
                  semanticLabel:
                      '${units.formatDistance(score.totalDistanceKm, decimals: score.totalDistanceKm < 10 ? 1 : 0)} distance',
                ),
                const _MetricDivider(),
                _Metric(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: const Color(0xFFFF6B4A),
                  value: '${score.streak}',
                  unit: score.streak == 1 ? 'day' : 'days',
                  semanticLabel:
                      '${score.streak} ${score.streak == 1 ? 'day' : 'days'} streak',
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Latest Drive',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (latest != null || onViewTrip != null)
                TextButton(
                  onPressed:
                      onViewTrip ?? () => context.push(AppRoutes.tripHistory),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('View all', style: TextStyle(color: secondary)),
                      Icon(Icons.chevron_right, color: secondary, size: 18),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          trips.when(
            // Only show the loading placeholder on the very first load.
            // A background refresh after cloud sync lands should update the
            // route in place, not flash back to a blank "Loading…" card.
            skipLoadingOnReload: true,
            loading: () =>
                const LatestDriveRoutePreview(route: [], isLoading: true),
            error: (error, stackTrace) => _MapPlaceholder(
              label: 'Couldn’t load your latest drive.',
              retry: () {
                ref.invalidate(accountTripSyncProvider);
                ref.invalidate(dashboardTripsProvider);
                ref.invalidate(driverScoreProvider);
              },
            ),
            data: (_) => latest == null
                ? ZeroTripLocationPreview(mapProvider: mapProvider)
                : LatestDriveRoutePreview.fromTrip(
                    trip: latest,
                    isDemo: latest.id.startsWith('local-demo'),
                    mapProvider: mapProvider,
                    onTap:
                        onViewTrip ??
                        () => context.push(
                          '${AppRoutes.tripDetails}/${latest.id}',
                          extra: latest,
                        ),
                  ),
          ),
          if (showActions) ...[
            const SizedBox(height: 28),
            SizedBox(
              key: startKey,
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: onStartTrip,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.radio_button_checked, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Start trip',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}

/// One stat: an icon, the number, and a small grey unit word;
/// [semanticLabel] carries the full meaning for screen readers.
class _Metric extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String unit;
  final String semanticLabel;
  const _Metric({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.unit,
    required this.semanticLabel,
  });
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 7),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: value,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      TextSpan(
                        text: ' $unit',
                        style: const TextStyle(
                          color: DashboardOverview.secondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    margin: const EdgeInsets.symmetric(vertical: 2),
    color: const Color(0xFF282828),
  );
}

class _MapPlaceholder extends StatelessWidget {
  final String label;
  final VoidCallback? retry;
  const _MapPlaceholder({required this.label, this.retry});
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1.85,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.route_outlined, color: Colors.white38, size: 32),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              color: DashboardOverview.secondary,
              fontSize: 13,
            ),
          ),
          if (retry != null)
            TextButton(
              onPressed: retry,
              child: const Text('Retry', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
    ),
  );
}

class _ScoreTrend extends CustomPainter {
  final List<double> scores;
  const _ScoreTrend(this.scores);
  @override
  void paint(Canvas canvas, Size size) {
    // Need at least 2 points to draw a line; division by (length-1) below
    // would produce NaN/Infinity with a single score.
    if (scores.length < 2) return;
    final low = scores.reduce((a, b) => a < b ? a : b);
    final high = scores.reduce((a, b) => a > b ? a : b);
    final spread = (high - low).clamp(10.0, 100.0);
    final points = List.generate(
      scores.length,
      (i) => Offset(
        5 + (size.width - 10) * i / (scores.length - 1),
        size.height -
            8 -
            (scores[i] - low + 5) / (spread + 10) * (size.height - 16),
      ),
    );
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    for (final p in points) {
      canvas.drawCircle(p, 2.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ScoreTrend oldDelegate) {
    if (oldDelegate.scores.length != scores.length) return true;
    for (var i = 0; i < scores.length; i++) {
      if (oldDelegate.scores[i] != scores[i]) return true;
    }
    return false;
  }
}

class _DashboardSummaryPager extends StatefulWidget {
  final Widget scorePage;
  final String distance;
  const _DashboardSummaryPager({
    required this.scorePage,
    required this.distance,
  });

  @override
  State<_DashboardSummaryPager> createState() => _DashboardSummaryPagerState();
}

class _DashboardSummaryPagerState extends State<_DashboardSummaryPager> {
  int page = 0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Column(
      children: [
        SizedBox(
          // The score page contains a 48px score plus the 54px trend chart,
          // its caption, and the section label. 125px clipped that content on
          // real iPhones (and more severely with larger accessibility text).
          height: (150 * scale).clamp(150.0, 210.0),
          child: PageView(
            onPageChanged: (value) => setState(() => page = value),
            children: [
              widget.scorePage,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Total distance',
                    style: TextStyle(
                      color: DashboardOverview.secondary,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.distance,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Text(
                    'Across all your recorded trips.',
                    style: TextStyle(
                      color: DashboardOverview.secondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: 'Summary page ${page + 1} of 2',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              2,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: page == index ? 16 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: page == index ? Colors.white : const Color(0xFF454545),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
