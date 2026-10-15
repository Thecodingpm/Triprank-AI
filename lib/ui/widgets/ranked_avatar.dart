import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/gamification/tier_system.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RankedAvatar — avatar image + tier-colored ring + optional PRO badge
// ─────────────────────────────────────────────────────────────────────────────

class RankedAvatar extends StatelessWidget {
  final String? avatarId;
  final double size;
  final int xp;
  final bool isPro;

  const RankedAvatar({
    super.key,
    this.avatarId,
    required this.size,
    this.xp = 0,
    this.isPro = false,
  });

  @override
  Widget build(BuildContext context) {
    final tier = getTierForXp(xp);
    final ringWidth = (size * 0.06).clamp(1.5, 3.0);
    final badgeSize = size * 0.35;

    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Tier-colored ring
          Container(
            width: size + 4,
            height: size + 4,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tier.color, width: ringWidth),
            ),
            padding: EdgeInsets.all(ringWidth / 2),
            child: AvatarImage.fromId(avatarId ?? '', size: size - ringWidth),
          ),

          // Tier badge — bottom right
          Positioned(
            bottom: -2,
            right: -2,
            child: TierBadge(tier: tier, size: badgeSize),
          ),

          // PRO badge — top left
          if (isPro)
            Positioned(
              top: -3,
              left: -3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF4DB8FF),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Text(
                  'PRO',
                  style: TextStyle(
                    fontSize: (size * 0.12).clamp(6.0, 9.0),
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: 0.5,
                    height: 1.2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TierBadge — small shield/icon with tier color
// ─────────────────────────────────────────────────────────────────────────────

class TierBadge extends StatelessWidget {
  final Tier tier;
  final double size;

  const TierBadge({super.key, required this.tier, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tier.color,
        border: Border.all(color: Colors.black, width: 1.5),
      ),
      child: Icon(tier.icon, size: size * 0.55, color: Colors.black),
    );
  }
}
