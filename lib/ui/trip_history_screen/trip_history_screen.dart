import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/ui/dashboard/latest_drive_route_preview.dart';

class TripHistoryScreen extends ConsumerWidget {
  const TripHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(tripHistoryProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _GridPainter())),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      if (context.canPop()) ...[
                        GestureDetector(
                          onTap: () => context.pop(),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF111111),
                              border: Border.all(
                                color: const Color(0xFF222222),
                              ),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      const Text(
                        'HISTORY',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 4,
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),

                // Body
                Expanded(
                  child: state.isLoading && state.trips.isEmpty
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white24,
                            strokeWidth: 2,
                          ),
                        )
                      : state.error != null && state.trips.isEmpty
                      ? _buildErrorState(ref)
                      : state.trips.isEmpty
                      ? _buildEmptyState(context)
                      : RefreshIndicator(
                          color: Colors.white,
                          backgroundColor: const Color(0xFF111111),
                          onRefresh: () =>
                              ref.read(tripHistoryProvider.notifier).refresh(),
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                            itemCount:
                                state.trips.length + (state.hasMore ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i == state.trips.length) {
                                // Defer the loadMore call outside the build
                                // phase to avoid calling setState/provider
                                // during a build.
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => ref
                                      .read(tripHistoryProvider.notifier)
                                      .loadMore(),
                                );
                                return const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white24,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                );
                              }
                              return _TripCard(
                                trip: state.trips[i],
                                displayIndex: i + 1,
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 32,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 20),
          Text(
            'COULD NOT LOAD TRIPS',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white.withValues(alpha: 0.5),
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Check your connection and try again',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 28),
          GestureDetector(
            onTap: () => ref.read(tripHistoryProvider.notifier).refresh(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'RETRY',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF222222)),
            ),
            child: Icon(
              Icons.directions_car_outlined,
              size: 32,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'NO TRIPS YET',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white.withValues(alpha: 0.5),
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start driving to see your history',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 28),
          GestureDetector(
            onTap: () => context.go(AppRoutes.dashboard),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'START FIRST TRIP',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripCard extends ConsumerWidget {
  final Trip trip;
  final int displayIndex;

  const _TripCard({required this.trip, required this.displayIndex});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitProvider);
    final date = DateFormat('MMM d, yyyy').format(trip.startTime);
    final time = DateFormat('h:mm a').format(trip.startTime);
    final analytics = trip.analytics;
    final tripName = trip.name?.trim().isNotEmpty == true
        ? trip.name!.trim()
        : 'Trip $displayIndex';
    final distance = analytics == null
        ? '-- ${units.distanceLabelLower}'
        : '${units.formatDistanceValue(analytics.totalDistanceKm, decimals: 1)} ${units.distanceLabelLower}';
    final duration = _formatDuration(trip.duration);

    void openRecap() => context.push('/trip-recap/${trip.id}', extra: trip);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Semantics(
        button: true,
        label: '$tripName, $date at $time. Open trip recap.',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: openRecap,
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              decoration: BoxDecoration(
                color: const Color(0xFF101115),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF24262B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 15, 12, 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tripName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$date  ·  $time',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white38,
                          size: 25,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: LatestDriveRoutePreview.fromTrip(
                      trip: trip,
                      enableLazyFetch: true,
                      aspectRatio: 1.72,
                      padding: 28,
                      onTap: openRecap,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                    child: Row(
                      children: [
                        _CompactDetail(
                          icon: Icons.route_rounded,
                          value: distance,
                        ),
                        const SizedBox(width: 18),
                        _CompactDetail(
                          icon: Icons.schedule_rounded,
                          value: duration,
                        ),
                        const Spacer(),
                        if (trip.isBusiness)
                          const Text(
                            'BUSINESS',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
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
      ),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inHours > 0) {
      final minutes = duration.inMinutes.remainder(60);
      return minutes == 0
          ? '${duration.inHours} hr'
          : '${duration.inHours} hr $minutes min';
    }
    if (duration.inMinutes > 0) return '${duration.inMinutes} min';
    return '${duration.inSeconds.clamp(0, 59)} sec';
  }
}

class _CompactDetail extends StatelessWidget {
  final IconData icon;
  final String value;

  const _CompactDetail({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.white38),
        const SizedBox(width: 6),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

// ── Background Grid ──────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 0.5;
    const step = 50.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
