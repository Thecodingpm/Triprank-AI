import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';

// ───────────────────────────────────────────────────────────────────────────────
// You Screen — Profile hub: drives, compete, account
// Pure black, matches app theme
// ───────────────────────────────────────────────────────────────────────────────

class YouScreen extends ConsumerStatefulWidget {
  const YouScreen({super.key});

  @override
  ConsumerState<YouScreen> createState() => _YouScreenState();
}

class _YouScreenState extends ConsumerState<YouScreen> {
  String _displayName = 'DRIVER';
  String? _avatarId;
  int _xp = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final service = ref.read(userProfileServiceProvider);
      final name = await service.getDisplayName();
      final avatarId = await service.getAvatarId();
      final repo = ref.read(tripRepositoryProvider);
      final stats = await repo.getUserStats();
      final xp = stats['xp'] as int? ?? 0;
      if (mounted) {
        setState(() {
          _displayName = name.toUpperCase();
          _avatarId = avatarId;
          _xp = xp;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ds = ref.watch(driverScoreProvider);
    final isPro = ref.watch(premiumServiceProvider).isPremium;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.05,
              child: CustomPaint(painter: _GridPainter()),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // ── Header ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 20, 20, 0),
                  child: Row(
                    children: [
                      RankedAvatar(
                        avatarId: _avatarId,
                        size: 44,
                        xp: _xp,
                        isPro: isPro,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  _displayName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.5,
                                    color: Colors.white,
                                  ),
                                ),
                                if (isPro) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFB800).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: const Color(0xFFFFB800).withValues(alpha: 0.4)),
                                    ),
                                    child: const Text(
                                      'PRO',
                                      style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Color(0xFFFFB800)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'LVL ${ds.level}  ·  ${ds.xp} XP',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF555555), letterSpacing: 0.3),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push(AppRoutes.profile),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF282828)),
                          ),
                          child: const Icon(Icons.settings_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── Stats Row ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      _StatBox(
                        label: 'TRIPS',
                        value: ds.totalTrips.toString(),
                        icon: Icons.route_rounded,
                      ),
                      const SizedBox(width: 10),
                      _StatBox(
                        label: 'DISTANCE',
                        value: '${ds.totalDistanceKm.toStringAsFixed(0)} km',
                        icon: Icons.straighten_rounded,
                      ),
                      const SizedBox(width: 10),
                      _StatBox(
                        label: 'SCORE',
                        value: ds.overallScore.round().toString(),
                        icon: Icons.star_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── Menu List ──
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // YOUR DRIVES
                        _SectionLabel(label: 'YOUR DRIVES'),
                        const SizedBox(height: 8),
                        _MenuItem(
                          icon: Icons.history_rounded,
                          label: 'TRIP HISTORY',
                          subtitle: '${ds.totalTrips} trips recorded',
                          onTap: () => context.push(AppRoutes.tripHistory),
                        ),
                        _MenuItem(
                          icon: Icons.bar_chart_rounded,
                          label: 'ANALYTICS',
                          subtitle: 'Drive insights & trends',
                          onTap: () => context.push(AppRoutes.analytics),
                        ),
                        _MenuItem(
                          icon: Icons.smart_toy_rounded,
                          label: 'AI COACH',
                          subtitle: 'Personalized driving tips',
                          onTap: () => context.push(AppRoutes.aiCoach),
                        ),

                        const SizedBox(height: 20),

                        // COMPETE
                        _SectionLabel(label: 'COMPETE'),
                        const SizedBox(height: 8),
                        _MenuItem(
                          icon: Icons.sports_motorsports_rounded,
                          label: '1V1 DRIVER BATTLE',
                          subtitle: 'Coming soon',
                          isAccent: false,
                          onTap: () => _showDriverBattleComingSoon(context),
                        ),

                        const SizedBox(height: 20),

                        // ACCOUNT
                        _SectionLabel(label: 'ACCOUNT'),
                        const SizedBox(height: 8),
                        _MenuItem(
                          icon: Icons.person_rounded,
                          label: 'PROFILE & SETTINGS',
                          subtitle: 'Name, vehicle, preferences',
                          onTap: () => context.push(AppRoutes.profile),
                        ),
                        if (!isPro)
                          _MenuItem(
                            icon: Icons.workspace_premium_rounded,
                            label: 'GO PREMIUM',
                            subtitle: 'Unlock all features',
                            isGold: true,
                            onTap: () => context.push(AppRoutes.premium),
                          ),
                      ],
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
}

// ───────────────────────────────────────────────────────────────────────────────
// Stat Box
// ───────────────────────────────────────────────────────────────────────────────

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatBox({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0D0D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1E1E1E)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────────
// Section Label
// ───────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 2.5,
        color: Color(0xFF444444),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────────
// Menu Item Row
// ───────────────────────────────────────────────────────────────────────────────

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool isAccent;
  final bool isGold;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
    this.isAccent = false,
    this.isGold = false,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = isGold
        ? const Color(0xFFFFB800)
        : isAccent
            ? const Color(0xFFFFB800)
            : null;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0D0D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: accentColor != null
                ? accentColor.withValues(alpha: 0.3)
                : const Color(0xFF1E1E1E),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accentColor != null
                    ? accentColor.withValues(alpha: 0.1)
                    : const Color(0xFF161616),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: accentColor != null
                      ? accentColor.withValues(alpha: 0.35)
                      : const Color(0xFF222222),
                  width: 0.8,
                ),
              ),
              child: Icon(
                icon,
                color: accentColor ?? Colors.white70,
                size: 17,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                      color: accentColor ?? Colors.white,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: accentColor?.withValues(alpha: 0.6) ?? const Color(0xFF333333),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────────
// Grid Painter
// ───────────────────────────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white..strokeWidth = 0.5;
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

void _showDriverBattleComingSoon(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0F1117),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1B1E28),
                border: Border.all(
                  color: const Color(0xFFE5A93C).withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.sports_motorsports_rounded,
                color: Color(0xFFE5A93C),
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '1V1 DRIVER BATTLE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.5,
                color: const Color(0xFFE5A93C).withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'COMING SOON',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Challenge friends to real-time sprint battles and live ghost comparisons. Coming soon in a future update.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E222D),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'GOT IT',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
