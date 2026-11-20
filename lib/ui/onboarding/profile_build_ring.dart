import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// "Building your profile" screen's hero visual — a circular progress ring
// in place of the static hero photo that used to sit there. Ported from an
// earlier onboarding prototype (built separately, inspired by SocialLite's
// own "setting things up" moment): a breathing halo behind the ring and a
// percentage counter that pops into a checkmark once done. The round
// stroke cap alone already gives the leading edge a soft, rounded tip —
// an earlier version also drew a separate glowing dot on top of it,
// which just doubled up with the cap into a visibly thicker blob.
//
// Scoped to its own widget (not state on the parent onboarding screen) so
// its halo's repeat() animation is tied to this widget's own lifetime —
// it starts and stops with this screen, instead of running for the rest
// of onboarding once this screen is left.
//
// The fill itself runs on its own continuous timer, matched to the
// checklist's total known duration, rather than jumping to catch up
// whenever a checklist item ticks. A ring implies smooth, continuous
// motion; driving it from 4 discrete "item done" events made it jump in
// four separate bursts instead of actually gliding.
// ─────────────────────────────────────────────────────────────────────────────

class ProfileBuildRing extends StatefulWidget {
  final bool done;
  final Duration duration;

  const ProfileBuildRing({
    super.key,
    required this.done,
    required this.duration,
  });

  @override
  State<ProfileBuildRing> createState() => _ProfileBuildRingState();
}

class _ProfileBuildRingState extends State<ProfileBuildRing>
    with TickerProviderStateMixin {
  late final AnimationController _halo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  static const _doneColor = Color(0xFF45C777);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _fill.value = 1;
      } else {
        _fill.forward();
      }
    });
  }

  @override
  void dispose() {
    _halo.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ringColor = widget.done ? _doneColor : Colors.white;
    return SizedBox(
      width: 180,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _halo,
            builder: (context, child) {
              final scale = 0.85 + 0.15 * Curves.easeInOut.transform(_halo.value);
              return Transform.scale(scale: scale, child: child);
            },
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ringColor.withValues(alpha: 0.08),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _fill,
            builder: (context, _) {
              // Once the real work finishes, snap straight to full rather
              // than waiting out whatever's left of the timer — "done" is
              // the authoritative signal, the timer is just there to make
              // the trip to 100% look continuous instead of lurching.
              final t = widget.done
                  ? 1.0
                  : Curves.easeInOut.transform(_fill.value);
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 150,
                    height: 150,
                    child: CircularProgressIndicator(
                      value: t,
                      strokeWidth: 10,
                      strokeCap: StrokeCap.round,
                      backgroundColor: const Color(0xFF242424),
                      color: ringColor,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: CurvedAnimation(parent: anim, curve: Curves.elasticOut),
                      child: child,
                    ),
                    child: widget.done
                        ? const Icon(
                            Icons.check_rounded,
                            key: ValueKey('done'),
                            size: 56,
                            color: _doneColor,
                          )
                        : Text(
                            '${(t * 100).round()}%',
                            key: const ValueKey('pct'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
