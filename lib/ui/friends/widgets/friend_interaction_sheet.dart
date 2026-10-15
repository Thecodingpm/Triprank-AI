import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'map_reactions_overlay.dart';

/// Friend data model for the interaction sheet.
class FriendTelemetryData {
  final String id;
  final String name;
  final String tag;
  final String initial;
  final String carModel;
  final bool isDriving;
  final int speedKmh;
  final int driveDurationMin;
  final int tripScore;
  final Color avatarColor;

  const FriendTelemetryData({
    required this.id,
    required this.name,
    required this.tag,
    required this.initial,
    required this.carModel,
    required this.isDriving,
    required this.speedKmh,
    required this.driveDurationMin,
    required this.tripScore,
    required this.avatarColor,
  });
}

/// Bottom sheet displaying friend telematics and interactive throwable reactions.
Future<MapReactionType?> showFriendInteractionSheet(
  BuildContext context, {
  required FriendTelemetryData friend,
}) {
  return showModalBottomSheet<MapReactionType>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _FriendInteractionSheet(friend: friend),
  );
}

class _FriendInteractionSheet extends StatelessWidget {
  final FriendTelemetryData friend;

  const _FriendInteractionSheet({required this.friend});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 32),
      decoration: BoxDecoration(
        color: const Color(0xFF13161D),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.75),
            blurRadius: 28,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Friend Header Row
          Row(
            children: [
              // Avatar
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: friend.avatarColor.withValues(alpha: 0.2),
                  border: Border.all(
                    color: friend.avatarColor,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: Text(
                    friend.initial,
                    style: TextStyle(
                      color: friend.avatarColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Name & Status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          friend.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          friend.tag,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: friend.isDriving
                                ? const Color(0xFF30D158)
                                : const Color(0xFF8E8E93),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          friend.isDriving
                              ? 'Driving now • ${friend.speedKmh} km/h'
                              : 'Parked',
                          style: TextStyle(
                            color: friend.isDriving
                                ? const Color(0xFF30D158)
                                : Colors.white54,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // View Profile
              IconButton(
                tooltip: 'Friend Profile',
                icon: const Icon(
                  Icons.account_circle_outlined,
                  color: Colors.white70,
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  GoRouter.of(
                    context,
                  ).push('${AppRoutes.friendProfile}/${friend.id}');
                },
              ),

              // Close
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white54),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Telematics Stats Grid
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1E26),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
            child: Row(
              children: [
                _buildStatItem('VEHICLE', friend.carModel, Icons.directions_car_rounded),
                _buildDivider(),
                _buildStatItem(
                  'SPEED',
                  friend.isDriving ? '${friend.speedKmh} km/h' : '0 km/h',
                  Icons.speed_rounded,
                  valueColor: friend.isDriving ? const Color(0xFF007AFF) : Colors.white70,
                ),
                _buildDivider(),
                _buildStatItem(
                  'SCORE',
                  '${friend.tripScore}',
                  Icons.shield_rounded,
                  valueColor: const Color(0xFF30D158),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Send Reaction Header
          const Row(
            children: [
              Text(
                'THROW & INTERACT',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              Spacer(),
              Text(
                'Tap to throw live 🎯',
                style: TextStyle(
                  color: Color(0xFF007AFF),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Reactions Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: MapReactionType.values.map((reaction) {
              return _buildReactionButton(context, reaction);
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    String label,
    String value,
    IconData icon, {
    Color valueColor = Colors.white,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: Colors.white38),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.white.withValues(alpha: 0.08),
    );
  }

  Widget _buildReactionButton(BuildContext context, MapReactionType reaction) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(reaction);
      },
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFF1B1F28),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: reaction == MapReactionType.tomato
                    ? const Color(0xFFFF3B30).withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.1),
                width: reaction == MapReactionType.tomato ? 1.5 : 1,
              ),
              boxShadow: [
                if (reaction == MapReactionType.tomato)
                  BoxShadow(
                    color: const Color(0xFFFF3B30).withValues(alpha: 0.25),
                    blurRadius: 10,
                  ),
              ],
            ),
            child: Center(
              child: Text(
                reaction.emoji,
                style: const TextStyle(fontSize: 26),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            reaction.name.split(' ').first,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
