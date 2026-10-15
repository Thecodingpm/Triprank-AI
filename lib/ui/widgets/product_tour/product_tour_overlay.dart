import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/ui/widgets/product_tour/product_tour_service.dart';
import 'package:trip_pulse_ai/ui/widgets/product_tour/tour_step.dart';

class ProductTour {
  static OverlayEntry? _currentOverlay;

  /// Shows the contextual spotlight product tour over the current screen.
  static Future<void> start(
    BuildContext context, {
    required List<TourStep> steps,
    bool checkPersistence = true,
    VoidCallback? onComplete,
  }) async {
    if (steps.isEmpty) return;

    if (checkPersistence) {
      final alreadyCompleted = await ProductTourService.hasCompletedTour();
      if (alreadyCompleted) return;
    }

    if (!context.mounted) return;

    // Dismiss any existing overlay
    _currentOverlay?.remove();
    _currentOverlay = null;

    final overlayState = Overlay.of(context, rootOverlay: true);

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _ProductTourOverlayWidget(
        steps: steps,
        onFinish: () async {
          await ProductTourService.markTourCompleted();
          entry.remove();
          _currentOverlay = null;
          onComplete?.call();
        },
      ),
    );

    _currentOverlay = entry;
    overlayState.insert(entry);
  }

  /// Programmatically dismiss the active product tour.
  static void dismiss() {
    _currentOverlay?.remove();
    _currentOverlay = null;
  }
}

class _ProductTourOverlayWidget extends StatefulWidget {
  final List<TourStep> steps;
  final VoidCallback onFinish;

  const _ProductTourOverlayWidget({
    required this.steps,
    required this.onFinish,
  });

  @override
  State<_ProductTourOverlayWidget> createState() =>
      _ProductTourOverlayWidgetState();
}

class _ProductTourOverlayWidgetState extends State<_ProductTourOverlayWidget>
    with TickerProviderStateMixin {
  int _currentIndex = 0;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  late AnimationController _spotlightController;
  late Animation<Rect?> _spotlightAnimation;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  Rect? _previousRect;
  Rect? _currentRect;

  @override
  void initState() {
    super.initState();

    // 1. Fade animation
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );

    // 2. Spotlight translation animation
    _spotlightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    // 3. Subtle breathing glow
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.97, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fadeController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _calculateAndAnimateSpotlight(initial: true);
      // Double check position after full layout stabilizes
      Future.delayed(const Duration(milliseconds: 80), () {
        if (mounted) _calculateAndAnimateSpotlight(initial: false);
      });
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _spotlightController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _calculateAndAnimateSpotlight({bool initial = false}) {
    if (!mounted || widget.steps.isEmpty) return;

    final step = widget.steps[_currentIndex];
    final key = step.targetKey;
    final context = key.currentContext;

    Rect targetRect;

    if (context != null) {
      final renderBox = context.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize && renderBox.attached) {
        final position = renderBox.localToGlobal(Offset.zero);
        final size = renderBox.size;

        targetRect = Rect.fromLTWH(
          position.dx - step.spotlightPadding.left,
          position.dy - step.spotlightPadding.top,
          size.width + step.spotlightPadding.horizontal,
          size.height + step.spotlightPadding.vertical,
        );
      } else {
        targetRect = _fallbackRect();
      }
    } else {
      targetRect = _fallbackRect();
    }

    if (!mounted) return;

    setState(() {
      _previousRect = _currentRect ?? targetRect;
      _currentRect = targetRect;

      _spotlightAnimation = RectTween(begin: _previousRect, end: _currentRect)
          .animate(
            CurvedAnimation(
              parent: _spotlightController,
              curve: Curves.easeInOutCubic,
            ),
          );
    });

    if (initial) {
      _spotlightController.value = 1.0;
    } else {
      _spotlightController.forward(from: 0.0);
    }
  }

  Rect _fallbackRect() {
    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width * 0.75,
      height: 90,
    );
  }

  void _nextStep() {
    if (_currentIndex < widget.steps.length - 1) {
      setState(() {
        _currentIndex++;
      });
      _calculateAndAnimateSpotlight();
    } else {
      _close();
    }
  }

  void _close() {
    _fadeController.reverse().then((_) {
      widget.onFinish();
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentStep = widget.steps[_currentIndex];
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final padding = mediaQuery.padding;

    return Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: const TextStyle(
          decoration: TextDecoration.none,
          fontFamily: 'Inter',
        ),
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _close();
          },
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _spotlightController,
                _pulseController,
              ]),
              builder: (context, child) {
                final activeRect =
                    _spotlightAnimation.value ?? _currentRect ?? Rect.zero;

                return Stack(
                  children: [
                    // ── Semi-Transparent Dim Overlay + Spotlight Cutout ──
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SpotlightPainter(
                          spotlightRect: activeRect,
                          borderRadius: currentStep.borderRadius,
                          isCircle: currentStep.isCircle,
                          pulseScale: _pulseAnimation.value,
                        ),
                      ),
                    ),

                    // ── Clean Floating Contextual Card with Dashed Arrow ──
                    _buildSpotlightCardWithArrow(
                      step: currentStep,
                      targetRect: activeRect,
                      screenSize: screenSize,
                      padding: padding,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpotlightCardWithArrow({
    required TourStep step,
    required Rect targetRect,
    required Size screenSize,
    required EdgeInsets padding,
  }) {
    const cardWidth = 235.0;
    const cardEstimatedHeight = 130.0;
    const arrowHeight = 30.0;
    const screenMargin = 20.0;

    final availableSpaceBelow =
        screenSize.height - targetRect.bottom - padding.bottom;
    final availableSpaceAbove = targetRect.top - padding.top;

    bool placeBelow = true;

    if (step.position == TooltipPosition.top) {
      placeBelow = false;
    } else if (step.position == TooltipPosition.bottom) {
      placeBelow = true;
    } else {
      if (availableSpaceBelow < cardEstimatedHeight + arrowHeight + 20 &&
          availableSpaceAbove > availableSpaceBelow) {
        placeBelow = false;
      } else {
        placeBelow = true;
      }
    }

    // Card top position
    double cardTop;
    if (placeBelow) {
      cardTop = math.min(
        targetRect.bottom + arrowHeight,
        screenSize.height - padding.bottom - cardEstimatedHeight - 12,
      );
    } else {
      cardTop = math.max(
        targetRect.top - arrowHeight - cardEstimatedHeight,
        padding.top + 12,
      );
    }

    // Card left position (centered relative to target, clamped to screen)
    final targetCenterX = targetRect.left + (targetRect.width / 2);
    double cardLeft = targetCenterX - (cardWidth / 2);
    cardLeft = cardLeft.clamp(
      screenMargin,
      screenSize.width - cardWidth - screenMargin,
    );

    // Arrow Anchor Points
    final cardCenterX = cardLeft + (cardWidth / 2);
    final cardAnchor = placeBelow
        ? Offset(cardCenterX, cardTop)
        : Offset(cardCenterX, cardTop + cardEstimatedHeight);

    final targetAnchor = placeBelow
        ? Offset(targetCenterX, targetRect.bottom + 2)
        : Offset(targetCenterX, targetRect.top - 2);

    final isLastStep = _currentIndex == widget.steps.length - 1;
    final ctaLabel = isLastStep ? 'Got it' : step.ctaText;

    return Stack(
      children: [
        // ── Dashed Curved Arrow ──
        Positioned.fill(
          child: CustomPaint(
            painter: _DashedArrowPainter(
              start: cardAnchor,
              end: targetAnchor,
              color: const Color(0xFFF59E0B),
            ),
          ),
        ),

        // ── Floating Clean Card ──
        Positioned(
          left: cardLeft,
          top: cardTop,
          width: cardWidth,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: Container(
              key: ValueKey('tour_step_clean_${step.id}'),
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              decoration: BoxDecoration(
                color: const Color(0xFF101016),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF242434), width: 1.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.75),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title + NEW Badge
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          step.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            decoration: TextDecoration.none,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (step.badgeText != null) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: step.badgeColor ?? const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            step.badgeText!,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),

                  // Description
                  Text(
                    step.description,
                    style: const TextStyle(
                      color: Color(0xFF9899AC),
                      fontSize: 11.8,
                      height: 1.35,
                      fontWeight: FontWeight.w400,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // CTA Button
                  SizedBox(
                    height: 28,
                    child: ElevatedButton(
                      onPressed: _nextStep,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF59E0B),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        ctaLabel,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Custom painter for the clean dashed curved pointer arrow
class _DashedArrowPainter extends CustomPainter {
  final Offset start;
  final Offset end;
  final Color color;

  _DashedArrowPainter({
    required this.start,
    required this.end,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final controlPoint = Offset(
      start.dx + (end.dx - start.dx) * 0.25,
      start.dy + (end.dy - start.dy) * 0.75,
    );

    final path = Path();
    path.moveTo(start.dx, start.dy);
    path.quadraticBezierTo(controlPoint.dx, controlPoint.dy, end.dx, end.dy);

    // Draw dashed path
    _drawDashedPath(canvas, path, paint, [4.0, 3.0]);

    // Draw Arrowhead pointing to end
    final angle = math.atan2(
      end.dy - controlPoint.dy,
      end.dx - controlPoint.dx,
    );
    const arrowSize = 5.5;

    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final arrowPath = Path();
    arrowPath.moveTo(end.dx, end.dy);
    arrowPath.lineTo(
      end.dx - arrowSize * math.cos(angle - math.pi / 6),
      end.dy - arrowSize * math.sin(angle - math.pi / 6),
    );
    arrowPath.lineTo(
      end.dx - arrowSize * math.cos(angle + math.pi / 6),
      end.dy - arrowSize * math.sin(angle + math.pi / 6),
    );
    arrowPath.close();

    canvas.drawPath(arrowPath, arrowPaint);
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint,
    List<double> dashArray,
  ) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      bool draw = true;
      int dashIndex = 0;

      while (distance < metric.length) {
        final len = dashArray[dashIndex % dashArray.length];
        if (draw) {
          final extract = metric.extractPath(
            distance,
            math.min(distance + len, metric.length),
          );
          canvas.drawPath(extract, paint);
        }
        distance += len;
        draw = !draw;
        dashIndex++;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedArrowPainter oldDelegate) {
    return oldDelegate.start != start ||
        oldDelegate.end != end ||
        oldDelegate.color != color;
  }
}

/// Custom painter for backdrop scrim + spotlight cutout
class _SpotlightPainter extends CustomPainter {
  final Rect spotlightRect;
  final double borderRadius;
  final bool isCircle;
  final double pulseScale;

  _SpotlightPainter({
    required this.spotlightRect,
    required this.borderRadius,
    required this.isCircle,
    required this.pulseScale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (spotlightRect.isEmpty) return;

    final backgroundPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.72)
      ..style = PaintingStyle.fill;

    final fullScreenPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    Path spotlightPath;
    if (isCircle) {
      final center = spotlightRect.center;
      final radius = math.max(spotlightRect.width, spotlightRect.height) / 2;
      spotlightPath = Path()
        ..addOval(Rect.fromCircle(center: center, radius: radius));
    } else {
      final spotlightRRect = RRect.fromRectAndRadius(
        spotlightRect,
        Radius.circular(borderRadius),
      );
      spotlightPath = Path()..addRRect(spotlightRRect);
    }

    // Difference creates transparent window
    final combinedPath = Path.combine(
      PathOperation.difference,
      fullScreenPath,
      spotlightPath,
    );

    canvas.drawPath(combinedPath, backgroundPaint);

    // Glowing border around spotlight
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75 * pulseScale)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    final outerGlow = Paint()
      ..color = Colors.white.withValues(alpha: 0.12 * pulseScale)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;

    if (isCircle) {
      final center = spotlightRect.center;
      final radius = math.max(spotlightRect.width, spotlightRect.height) / 2;
      canvas.drawCircle(center, radius, borderPaint);
      canvas.drawCircle(center, radius + 1.5, outerGlow);
    } else {
      final spotlightRRect = RRect.fromRectAndRadius(
        spotlightRect,
        Radius.circular(borderRadius),
      );
      canvas.drawRRect(spotlightRRect, borderPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          spotlightRect.inflate(2.0),
          Radius.circular(borderRadius + 2.0),
        ),
        outerGlow,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) {
    return oldDelegate.spotlightRect != spotlightRect ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isCircle != isCircle ||
        oldDelegate.pulseScale != pulseScale;
  }
}
