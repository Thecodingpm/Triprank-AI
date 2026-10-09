import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/ui/widgets/product_tour/product_tour_service.dart';

/// A reusable badge + popover widget for highlighting genuinely new features.
class NewFeatureBadge extends StatefulWidget {
  /// Unique identifier for this feature (e.g., 'ai_ghost_battles', 'mileage_leaderboard').
  final String featureKey;

  /// Title of the feature shown in the discovery card.
  final String title;

  /// Short 1-2 sentence description of what the feature does.
  final String description;

  /// The child widget (icon, button, header, or card) to attach the badge to.
  final Widget child;

  /// Custom badge label (defaults to 'NEW').
  final String badgeText;

  /// Optional custom alignment for the badge relative to child.
  final Alignment badgeAlignment;

  const NewFeatureBadge({
    super.key,
    required this.featureKey,
    required this.title,
    required this.description,
    required this.child,
    this.badgeText = 'NEW',
    this.badgeAlignment = Alignment.topRight,
  });

  @override
  State<NewFeatureBadge> createState() => _NewFeatureBadgeState();
}

class _NewFeatureBadgeState extends State<NewFeatureBadge> {
  bool _isVisible = false;

  @override
  void initState() {
    super.initState();
    _checkVisibility();
  }

  Future<void> _checkVisibility() async {
    final hasSeen = await ProductTourService.hasSeenFeature(widget.featureKey);
    if (mounted && !hasSeen) {
      setState(() => _isVisible = true);
    }
  }

  void _showDiscoveryPopover() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _FeatureDiscoveryCard(
        title: widget.title,
        description: widget.description,
        onDismiss: () async {
          await ProductTourService.markFeatureSeen(widget.featureKey);
          if (mounted) setState(() => _isVisible = false);
          if (ctx.mounted) Navigator.pop(ctx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isVisible) return widget.child;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned(
          top: -6,
          right: -6,
          child: GestureDetector(
            onTap: _showDiscoveryPopover,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('✨ ', style: TextStyle(fontSize: 8)),
                  Text(
                    widget.badgeText,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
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

class _FeatureDiscoveryCard extends StatelessWidget {
  final String title;
  final String description;
  final VoidCallback onDismiss;

  const _FeatureDiscoveryCard({
    required this.title,
    required this.description,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        16,
        22,
        MediaQuery.of(context).padding.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 32,
              height: 3.5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ✨ NEW Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C28),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF2C2C3E)),
            ),
            child: const Text(
              '✨ NEW FEATURE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Title
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),

          // Description
          Text(
            description,
            style: const TextStyle(
              color: Color(0xFF9E9EAF),
              fontSize: 13,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 18),

          // Action Button
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: onDismiss,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 0,
              ),
              child: const Text(
                'Got it',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
