import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';

/// Full-width timeline slider with event markers, elapsed/remaining time,
/// and speed multiplier control — ride-playback style.
class ReplayTimelineSlider extends StatelessWidget {
  final double progress;
  final Duration elapsed;
  final Duration total;
  final bool isPlaying;
  final ReplaySpeed speed;
  final List<DrivingEvent> events;
  final Duration tripStart; // millisSinceEpoch of trip.startTime as Duration
  final ValueChanged<double> onSeek;
  final VoidCallback? onScrubStart;
  final VoidCallback? onScrubEnd;
  final VoidCallback onPlayPause;
  final VoidCallback onSpeedCycle;
  final VoidCallback? onSkipNext;
  final VoidCallback? onSkipPrevious;

  const ReplayTimelineSlider({
    super.key,
    required this.progress,
    required this.elapsed,
    required this.total,
    required this.isPlaying,
    required this.speed,
    required this.events,
    required this.tripStart,
    required this.onSeek,
    this.onScrubStart,
    this.onScrubEnd,
    required this.onPlayPause,
    required this.onSpeedCycle,
    this.onSkipNext,
    this.onSkipPrevious,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xF00A0A14),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Event-dotted scrub bar ──
            _EventScrubBar(
              progress: progress,
              events: events,
              totalDuration: total,
              tripStart: tripStart,
              onSeek: onSeek,
              onScrubStart: onScrubStart,
              onScrubEnd: onScrubEnd,
            ),
            const SizedBox(height: 4),

            // ── Time labels ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _fmt(elapsed),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.4),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    '-${_fmt(total - elapsed)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.4),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // ── Controls row ──
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Speed button
                GestureDetector(
                  onTap: onSpeedCycle,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4DB8FF).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: const Color(0xFF4DB8FF).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      speed.label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: Color(0xFF4DB8FF),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Skip to previous event
                _ControlButton(
                  icon: Icons.skip_previous_rounded,
                  onTap: onSkipPrevious,
                ),
                const SizedBox(width: 12),

                // Play / Pause button
                GestureDetector(
                  onTap: onPlayPause,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF4DB8FF),
                    ),
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Skip to next event
                _ControlButton(
                  icon: Icons.skip_next_rounded,
                  onTap: onSkipNext,
                ),
                const SizedBox(width: 16),

                // Reset button
                _ControlButton(
                  icon: Icons.replay_rounded,
                  onTap: () => onSeek(0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '$h:${_pad(m)}:${_pad(s)}';
    return '$m:${_pad(s)}';
  }

  String _pad(int n) => n.toString().padLeft(2, '0');
}

// ─── Event Scrub Bar ──────────────────────────────────────
class _EventScrubBar extends StatelessWidget {
  final double progress;
  final List<DrivingEvent> events;
  final Duration totalDuration;
  final Duration tripStart;
  final ValueChanged<double> onSeek;
  final VoidCallback? onScrubStart;
  final VoidCallback? onScrubEnd;

  const _EventScrubBar({
    required this.progress,
    required this.events,
    required this.totalDuration,
    required this.tripStart,
    required this.onSeek,
    this.onScrubStart,
    this.onScrubEnd,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (_) {
            onScrubStart?.call();
          },
          onHorizontalDragStart: (d) {
            onScrubStart?.call();
            final newProgress = (d.localPosition.dx / width).clamp(0.0, 1.0);
            onSeek(newProgress);
          },
          onHorizontalDragUpdate: (d) {
            final newProgress = (d.localPosition.dx / width).clamp(0.0, 1.0);
            onSeek(newProgress);
          },
          onHorizontalDragEnd: (_) {
            onScrubEnd?.call();
          },
          onHorizontalDragCancel: () {
            onScrubEnd?.call();
          },
          onTapDown: (d) {
            onScrubStart?.call();
            final newProgress = (d.localPosition.dx / width).clamp(0.0, 1.0);
            onSeek(newProgress);
            onScrubEnd?.call();
          },
          child: SizedBox(
            height: 32,
            width: width,
            child: CustomPaint(
              painter: _ScrubBarPainter(
                progress: progress,
                events: events,
                totalDurationMs: totalDuration.inMilliseconds,
                tripStartMs: tripStart.inMilliseconds,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScrubBarPainter extends CustomPainter {
  final double progress;
  final List<DrivingEvent> events;
  final int totalDurationMs;
  final int tripStartMs;

  _ScrubBarPainter({
    required this.progress,
    required this.events,
    required this.totalDurationMs,
    required this.tripStartMs,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, y - 2, size.width, 4),
      const Radius.circular(2),
    );

    // Track
    canvas.drawRRect(
      trackRect,
      Paint()..color = Colors.white.withValues(alpha: 0.08),
    );

    // Played portion
    final playedWidth = size.width * progress;
    if (playedWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, y - 2, playedWidth, 4),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xFF4DB8FF),
      );
    }

    // Event dots
    if (totalDurationMs > 0) {
      for (final event in events) {
        final eventMs = event.timestamp.millisecondsSinceEpoch - tripStartMs;
        final t = (eventMs / totalDurationMs).clamp(0.0, 1.0);
        final x = t * size.width;
        final color = event.isNegative
            ? const Color(0xFFFF4757)
            : const Color(0xFF4DB8FF);
        canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
      }
    }

    // Thumb
    final thumbX = playedWidth.clamp(6.0, size.width - 6);
    canvas.drawCircle(
      Offset(thumbX, y),
      7,
      Paint()
        ..color = const Color(0xFF4DB8FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(Offset(thumbX, y), 5, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(thumbX, y),
      3,
      Paint()..color = const Color(0xFF4DB8FF),
    );
  }

  @override
  bool shouldRepaint(covariant _ScrubBarPainter old) =>
      old.progress != progress || old.events.length != events.length;
}

// ─── Small control button (skip / reset) ──────────────────
class _ControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _ControlButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.06),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Icon(
          icon,
          size: 18,
          color: Colors.white.withValues(alpha: onTap != null ? 0.6 : 0.2),
        ),
      ),
    );
  }
}
