import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

final dashboardTripsProvider = FutureProvider<List<Trip>>((ref) async {
  final repository = ref.watch(tripRepositoryProvider);
  final recording = ref.watch(
    tripRecordingProvider.select((state) => state.status),
  );
  // Reload the completed summary when recording returns to idle.
  if (recording != RecordingState.idle) return const [];
  final summaries = await repository.getAllTrips(limit: 7, includeRoute: false);
  if (summaries.isEmpty) return summaries;
  final latest = await repository.getTripById(summaries.first.id);
  return [latest ?? summaries.first, ...summaries.skip(1)];
});

class DashboardOverview extends ConsumerWidget {
  final Key startKey;
  final Key battleKey;
  final VoidCallback onStartTrip;
  const DashboardOverview({
    super.key,
    required this.startKey,
    required this.battleKey,
    required this.onStartTrip,
  });
  static const secondary = Color(0xFFA3A3A3);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(tripRecordingProvider.select((state) => state.status), (
      previous,
      next,
    ) {
      if (previous != next && next == RecordingState.idle) {
        ref.invalidate(driverScoreProvider);
      }
    });
    final score = ref.watch(driverScoreProvider);
    final units = ref.watch(unitProvider);
    final trips = ref.watch(dashboardTripsProvider);
    final latest = trips.asData?.value.firstOrNull;
    final scores =
        trips.asData?.value.reversed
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
                            : '—',
                        style: const TextStyle(
                          fontSize: 76,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                          letterSpacing: -3,
                        ),
                      ),
                      if (hasTrips)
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
                        style: const TextStyle(color: secondary, fontSize: 12),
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
          const SizedBox(height: 24),
          const Divider(color: Color(0xFF282828), height: 1),
          const SizedBox(height: 20),
          Row(
            children: [
              _Metric(value: '${score.totalTrips}', label: 'Trips'),
              _Metric(
                value: units.formatDistance(
                  score.totalDistanceKm,
                  decimals: score.totalDistanceKm < 10 ? 1 : 0,
                ),
                label: 'Distance',
              ),
              _Metric(
                value: '${score.streak} ${score.streak == 1 ? 'day' : 'days'}',
                label: 'Streak',
              ),
            ],
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Latest drive',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => context.push(
                  latest == null
                      ? AppRoutes.tripHistory
                      : '${AppRoutes.tripDetails}/${latest.id}',
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      latest == null ? 'History' : 'View trip',
                      style: const TextStyle(color: secondary),
                    ),
                    const Icon(Icons.chevron_right, color: secondary, size: 18),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          trips.when(
            loading: () =>
                const _MapPlaceholder(label: 'Loading latest drive…'),
            error: (error, stackTrace) => _MapPlaceholder(
              label: 'Couldn’t load your latest drive.',
              retry: () => ref.invalidate(dashboardTripsProvider),
            ),
            data: (_) => latest == null
                ? const _MapPlaceholder(label: 'Your first route starts here.')
                : _LatestRoute(trip: latest),
          ),
          const SizedBox(height: 12),
          if (latest?.analytics != null)
            Text(
              '${units.formatDistance(latest!.analytics!.totalDistanceKm)}   ·   ${latest.analytics!.totalDuration.inMinutes} min   ·   ${units.speed(latest.analytics!.avgSpeedKmh).toStringAsFixed(0)} ${units.speedLabelLower}',
              style: const TextStyle(color: secondary, fontSize: 13),
            ),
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
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Start recording while parked',
              style: TextStyle(color: secondary, fontSize: 12),
            ),
          ),
          const SizedBox(height: 24),
          ListTile(
            key: battleKey,
            contentPadding: EdgeInsets.zero,
            minLeadingWidth: 28,
            leading: const Icon(
              Icons.sports_motorsports_outlined,
              color: Colors.white70,
            ),
            title: const Text(
              '1v1 Driver Battle',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!ref.watch(premiumServiceProvider).isPremium)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white38),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'PRO',
                      style: TextStyle(color: Colors.white70, fontSize: 10),
                    ),
                  ),
                const SizedBox(width: 12),
                const Icon(Icons.chevron_right, color: secondary),
              ],
            ),
            onTap: () => context.push(AppRoutes.driverBattle),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String value, label;
  const _Metric({required this.value, required this.label});
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            color: DashboardOverview.secondary,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class _LatestRoute extends StatefulWidget {
  final Trip trip;
  const _LatestRoute({required this.trip});
  @override
  State<_LatestRoute> createState() => _LatestRouteState();
}

class _LatestRouteState extends State<_LatestRoute> {
  bool _fitted = false;
  Trip get trip => widget.trip;
  @override
  void didUpdateWidget(_LatestRoute oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != trip.id || oldWidget.trip.route != trip.route) {
      _fitted = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = trip.route
        .where(
          (p) =>
              p.latitude.isFinite &&
              p.longitude.isFinite &&
              p.latitude.abs() <= 90 &&
              p.longitude.abs() <= 180,
        )
        .map((p) => MapCoordinate(p.latitude, p.longitude))
        .toList();
    return Semantics(
      button: true,
      label: 'Open latest trip',
      child: GestureDetector(
        onTap: () => context.push('${AppRoutes.tripDetails}/${trip.id}'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 1.85,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (route.length >= 2)
                  IgnorePointer(
                    child: TripMapView(
                      provider: MapProviderType.legacy,
                      key: ValueKey(trip.id),
                      route: route,
                      theme: const TripMapTheme(
                        routeColor: Colors.white,
                        routeWidth: 3,
                        routeGlowColor: Colors.transparent,
                        routeGlowWidth: 0,
                        startMarkerColor: Colors.white,
                        endMarkerColor: Colors.white,
                      ),
                      initialCenter: route.first,
                      onMapReady: (controller) {
                        if (!_fitted && controller.isReady) {
                          _fitted = true;
                          controller.fitRoute(route, padding: 28);
                        }
                      },
                    ),
                  )
                else
                  const ColoredBox(
                    color: Color(0xFF171717),
                    child: Center(
                      child: Text(
                        'Route unavailable',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 74,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xDD000000)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.name?.trim().isNotEmpty == true
                            ? trip.name!
                            : 'Latest drive',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('MMM d · h:mm a').format(trip.startTime),
                        style: const TextStyle(
                          color: Color(0xFFCBCBCB),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
  bool shouldRepaint(_ScoreTrend oldDelegate) => oldDelegate.scores != scores;
}
