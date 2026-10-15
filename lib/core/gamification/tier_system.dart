import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Tier System — Racing Ranks
// ─────────────────────────────────────────────────────────────────────────────

enum Tier {
  bronze,
  silver,
  gold,
  platinum,
  diamond,
  obsidian;

  String get label {
    switch (this) {
      case Tier.bronze:
        return 'BRONZE';
      case Tier.silver:
        return 'SILVER';
      case Tier.gold:
        return 'GOLD';
      case Tier.platinum:
        return 'PLATINUM';
      case Tier.diamond:
        return 'DIAMOND';
      case Tier.obsidian:
        return 'OBSIDIAN';
    }
  }

  Color get color {
    switch (this) {
      case Tier.bronze:
        return const Color(0xFFCD7F32);
      case Tier.silver:
        return const Color(0xFFC0C0C0);
      case Tier.gold:
        return const Color(0xFFFFD700);
      case Tier.platinum:
        return const Color(0xFF4DB8FF);
      case Tier.diamond:
        return const Color(0xFFB388FF);
      case Tier.obsidian:
        return const Color(0xFFFF4757);
    }
  }

  IconData get icon {
    switch (this) {
      case Tier.bronze:
        return Icons.shield_outlined;
      case Tier.silver:
        return Icons.shield_outlined;
      case Tier.gold:
        return Icons.shield;
      case Tier.platinum:
        return Icons.diamond_outlined;
      case Tier.diamond:
        return Icons.diamond;
      case Tier.obsidian:
        return Icons.local_fire_department_rounded;
    }
  }

  int get minXp {
    switch (this) {
      case Tier.bronze:
        return 0;
      case Tier.silver:
        return 500;
      case Tier.gold:
        return 1500;
      case Tier.platinum:
        return 4000;
      case Tier.diamond:
        return 8000;
      case Tier.obsidian:
        return 15000;
    }
  }

  /// XP needed to reach next tier. Null for max tier.
  int? get nextTierXp {
    switch (this) {
      case Tier.bronze:
        return 500;
      case Tier.silver:
        return 1500;
      case Tier.gold:
        return 4000;
      case Tier.platinum:
        return 8000;
      case Tier.diamond:
        return 15000;
      case Tier.obsidian:
        return null;
    }
  }
}

/// Get tier for a given XP amount.
Tier getTierForXp(int xp) {
  if (xp >= 15000) return Tier.obsidian;
  if (xp >= 8000) return Tier.diamond;
  if (xp >= 4000) return Tier.platinum;
  if (xp >= 1500) return Tier.gold;
  if (xp >= 500) return Tier.silver;
  return Tier.bronze;
}

/// Progress 0.0–1.0 within current tier toward next tier.
double tierProgress(int xp) {
  final tier = getTierForXp(xp);
  final nextXp = tier.nextTierXp;
  if (nextXp == null) return 1.0; // Max tier
  final range = nextXp - tier.minXp;
  if (range <= 0) return 1.0;
  return ((xp - tier.minXp) / range).clamp(0.0, 1.0);
}
