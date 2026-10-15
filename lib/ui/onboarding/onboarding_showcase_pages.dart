import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Minimal Gray & White Telemetry 3-Slide Showcase for TripRank AI.
/// Clean, high-contrast, free of distracting blue/cyan colors.
class OnboardingShowcasePage extends StatefulWidget {
  final int step; // 0, 1, or 2
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onBack;

  const OnboardingShowcasePage({
    super.key,
    required this.step,
    required this.onNext,
    required this.onSkip,
    required this.onBack,
  });

  @override
  State<OnboardingShowcasePage> createState() => _OnboardingShowcasePageState();
}

class _OnboardingShowcasePageState extends State<OnboardingShowcasePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // ── Top Navigation Bar: Back, 3-Segment Indicator, Skip ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back Button
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onBack();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF242424)),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),

                  // 3-Segment Indicator (Pure White Pill + Gray Dots)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (index) {
                      final isActive = index == widget.step;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: isActive ? 22 : 6,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isActive
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      );
                    }),
                  ),

                  // Skip Button
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSkip();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(flex: 1),

            // ── Visual Center Stage ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SizedBox(
                height: 270,
                child: Center(
                  child: switch (widget.step) {
                    0 => _SpeedometerStage(animation: _animController),
                    1 => _LeaderboardStage(animation: _animController),
                    _ => _AiIntelligenceStage(animation: _animController),
                  },
                ),
              ),
            ),

            const Spacer(flex: 2),

            // ── Title & Subtitle ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  Text(
                    switch (widget.step) {
                      0 => 'Track Every Drive',
                      1 => 'Climb the Leaderboards',
                      _ => 'Driver Intelligence',
                    },
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: Colors.white,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    switch (widget.step) {
                      0 =>
                        'Precision telemetry, speed arcs, and live driving score.',
                      1 =>
                        'Compete across city, regional, and global driver ranks.',
                      _ =>
                        'Real-time cornering, acceleration, and trip scoring.',
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      color: Colors.white.withValues(alpha: 0.5),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(flex: 2),

            // ── Solid White Next / Continue Button ──
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                0,
                24,
                math.max(16, bottomInset + 10),
              ),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onNext();
                },
                child: Container(
                  width: double.infinity,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(27),
                  ),
                  child: Center(
                    child: Text(
                      widget.step == 2 ? 'Continue' : 'Next',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 1: Minimal Gray & White Speedometer
// ─────────────────────────────────────────────────────────────────────────────
class _SpeedometerStage extends StatelessWidget {
  final Animation<double> animation;

  const _SpeedometerStage({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final speed = (74 + (animation.value * 50)).round();
        final progress = (speed - 40) / 120.0;

        return SizedBox(
          width: 230,
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(220, 220),
                painter: _MonochromeGaugePainter(progress: progress),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$speed',
                    style: const TextStyle(
                      fontSize: 68,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'km/h',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MonochromeGaugePainter extends CustomPainter {
  final double progress;

  _MonochromeGaugePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    const totalTicks = 42;
    const startAngle = 0.75 * math.pi;
    const sweepAngle = 1.5 * math.pi;

    final activeTicks = (totalTicks * progress.clamp(0.0, 1.0)).round();

    // Outer subtle guide circle
    final guidePaint = Paint()
      ..color = const Color(0xFF1C1C1C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius + 4, guidePaint);

    // Segmented ticks
    for (int i = 0; i < totalTicks; i++) {
      final angle = startAngle + (i / (totalTicks - 1)) * sweepAngle;
      final isLit = i <= activeTicks;

      final innerR = radius - 10;
      final outerR = radius + (isLit ? 1 : 0);

      final p1 = Offset(
        center.dx + innerR * math.cos(angle),
        center.dy + innerR * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + outerR * math.cos(angle),
        center.dy + outerR * math.sin(angle),
      );

      final tickPaint = Paint()
        ..color = isLit ? Colors.white : const Color(0xFF262626)
        ..strokeWidth = isLit ? 3.0 : 2.0
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(p1, p2, tickPaint);
    }

    // Active cursor indicator
    final cursorAngle = startAngle + (progress.clamp(0.0, 1.0) * sweepAngle);
    final cursorOffset = Offset(
      center.dx + radius * math.cos(cursorAngle),
      center.dy + radius * math.sin(cursorAngle),
    );

    canvas.drawCircle(cursorOffset, 3.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _MonochromeGaugePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 2: Minimal Gray & White Leaderboard Stage
// ─────────────────────────────────────────────────────────────────────────────
class _LeaderboardStage extends StatelessWidget {
  final Animation<double> animation;

  const _LeaderboardStage({required this.animation});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF222222)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text('🛣️', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 8),
                  const Text(
                    'Distance',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              Text(
                'Live',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          _buildRow(
            rankEmoji: '🥇',
            name: 'chaudhryyy_1',
            location: 'BMW M3 • Region Rank',
            score: '12.6k km',
          ),
          const SizedBox(height: 8),
          _buildRow(
            rankEmoji: '🥈',
            name: 'Malik Daniyal',
            location: 'Porsche 911 • Region Rank',
            score: '12.5k km',
          ),
          const SizedBox(height: 8),
          _buildRow(
            rankEmoji: '🥉',
            name: 'szhgillani',
            location: 'Mercedes C63 • Region Rank',
            score: '11.9k km',
          ),
        ],
      ),
    );
  }

  Widget _buildRow({
    required String rankEmoji,
    required String name,
    required String location,
    required String score,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF181818),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF262626)),
      ),
      child: Row(
        children: [
          Text(rankEmoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                Text(
                  location,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
          Text(
            score,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGE 3: Minimal Gray & White Holographic Stage
// ─────────────────────────────────────────────────────────────────────────────
class _AiIntelligenceStage extends StatelessWidget {
  final Animation<double> animation;

  const _AiIntelligenceStage({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final angle = animation.value * 2 * math.pi;

        return SizedBox(
          width: double.infinity,
          height: 250,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Wireframe Pedestal
              CustomPaint(
                size: const Size(250, 180),
                painter: _MonochromeRingsPainter(angle: angle),
              ),

              // Minimalist White Car Icon
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF161616),
                  border: Border.all(color: const Color(0xFF2E2E2E)),
                ),
                child: const Icon(
                  Icons.directions_car_rounded,
                  size: 38,
                  color: Colors.white,
                ),
              ),

              // Floating Tag 1
              Positioned(
                top: 20 + (animation.value * 4),
                right: 16,
                child: _buildBadge(
                  label: 'Safety Score',
                  value: '98 A+',
                ),
              ),

              // Floating Tag 2
              Positioned(
                bottom: 20 - (animation.value * 4),
                left: 16,
                child: _buildBadge(
                  label: 'Cornering Rhythm',
                  value: 'Optimal',
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBadge({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonochromeRingsPainter extends CustomPainter {
  final double angle;

  _MonochromeRingsPainter({required this.angle});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 10);

    final ringPaint = Paint()
      ..color = const Color(0xFF282828)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final outerRect = Rect.fromCenter(
      center: center,
      width: size.width * 0.85,
      height: 64,
    );
    canvas.drawOval(outerRect, ringPaint);

    final innerRect = Rect.fromCenter(
      center: center,
      width: size.width * 0.6,
      height: 42,
    );
    canvas.drawOval(innerRect, ringPaint..color = const Color(0xFF1E1E1E));

    // Subtle white tracking dot
    final dotX = center.dx + (size.width * 0.425) * math.cos(angle);
    final dotY = center.dy + 32 * math.sin(angle);
    canvas.drawCircle(Offset(dotX, dotY), 3, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _MonochromeRingsPainter oldDelegate) {
    return oldDelegate.angle != angle;
  }
}
