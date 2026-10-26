import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// A pill track with a draggable handle: dragging it past [threshold] of the
/// way fires [onConfirm]; releasing short of that springs it back. Screen
/// readers get a plain button whose activation confirms directly.
class SlideToConfirm extends StatefulWidget {
  final String label;
  final String successLabel;
  final Future<void> Function() onConfirm;

  /// Fraction of the track (0-1) the handle must cross to confirm.
  final double threshold;

  const SlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirm,
    this.successLabel = 'Starting…',
    this.threshold = 0.95,
  });

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  static const double _height = 62;
  static const double _handle = 50;
  static const double _padding = 6;
  // Critically damped: settles without bouncing, since the handle can't
  // travel past either end of the track anyway.
  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 500,
    damping: 45,
  );

  // Handle position as a fraction of the track's travel: 0 start, 1 end.
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
  );
  bool _confirmed = false;

  // Where on the handle the finger grabbed it, so the handle stays under the
  // finger instead of trailing it by the drag-start distance.
  double _grabOffset = 0;

  // Handle travel in pixels; read from the laid-out size so the control has
  // no LayoutBuilder (which can't report intrinsic sizes to its parents).
  double get _range {
    final width = context.size?.width ?? 0;
    return (width - _handle - _padding * 2).clamp(1.0, double.infinity);
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _settle(double to, {double velocity = 0}) {
    if (_reduceMotion) {
      _position.value = to;
      return;
    }
    _position.animateWith(
      SpringSimulation(_spring, _position.value, to, velocity),
    );
  }

  Future<void> _confirm() async {
    if (_confirmed) return;
    _position.stop();
    setState(() => _confirmed = true);
    if (_reduceMotion) {
      _position.value = 1;
    } else {
      _position.animateTo(
        1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
      );
    }
    HapticFeedback.mediumImpact();
    try {
      await widget.onConfirm();
    } finally {
      // Still here means the action didn't take the user away (e.g. a
      // permission was declined), so make the control usable again.
      if (mounted) {
        setState(() => _confirmed = false);
        _settle(0);
      }
    }
  }

  double get _trackLeft =>
      (context.findRenderObject()! as RenderBox).localToGlobal(Offset.zero).dx;

  void _onDragDown(DragDownDetails details) {
    if (_confirmed) return;
    _position.stop();
    final handleLeft =
        _trackLeft + _padding + _position.value.clamp(0.0, 1.0) * _range;
    _grabOffset = details.globalPosition.dx - handleLeft;
  }

  void _onDragStart(DragStartDetails _) {
    if (_confirmed) return;
    HapticFeedback.selectionClick();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_confirmed) return;
    final left =
        details.globalPosition.dx - _grabOffset - _trackLeft - _padding;
    _position.value = (left / _range).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_confirmed) return;
    if (_position.value >= widget.threshold) {
      _confirm();
    } else {
      _settle(0, velocity: details.velocity.pixelsPerSecond.dx / _range);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: _confirm,
      // Repaints only the slider while dragging, not the screen behind it.
      child: RepaintBoundary(
        child: Container(
          height: _height,
          decoration: const ShapeDecoration(
            color: Colors.white,
            shape: StadiumBorder(),
          ),
          child: AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final progress = _position.value.clamp(0.0, 1.0);
              return Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: _handle + _padding + 8,
                        right: 18,
                      ),
                      child: Opacity(
                        opacity: _confirmed
                            ? 1
                            : (1 - progress / 0.7).clamp(0.0, 1.0),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _confirmed ? widget.successLabel : widget.label,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(_padding),
                      child: Align(
                        alignment: Alignment(progress * 2 - 1, 0),
                        child: RawGestureDetector(
                          behavior: HitTestBehavior.opaque,
                          gestures: {
                            HorizontalDragGestureRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  HorizontalDragGestureRecognizer
                                >(HorizontalDragGestureRecognizer.new, (r) {
                                  r
                                    // Start tracking almost immediately rather
                                    // than after the default ~18pt of travel.
                                    ..gestureSettings =
                                        const DeviceGestureSettings(
                                          touchSlop: 3,
                                        )
                                    ..dragStartBehavior = DragStartBehavior.down
                                    ..onDown = _onDragDown
                                    ..onStart = _onDragStart
                                    ..onUpdate = _onDragUpdate
                                    ..onEnd = _onDragEnd;
                                }),
                          },
                          child: Container(
                            width: _handle,
                            height: _handle,
                            decoration: const BoxDecoration(
                              color: Colors.black,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _confirmed
                                  ? Icons.check_rounded
                                  : Icons.keyboard_double_arrow_right_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
