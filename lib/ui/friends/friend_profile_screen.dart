import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/domain/friend_profile_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/destination_search_sheet.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

/// Permanent Friend Profile screen in TripRank.
///
/// Serves as the central social destination for an accepted friend:
/// - Displays canonical Driver Index, verified aggregates, and current vehicle.
/// - Live driving presence awareness (Driving Now vs Parked).
/// - Primary action into existing Drive Together architecture (single-friend shortcut).
/// - History of shared drives linking directly to group recaps.
/// - Secondary menu for removing and blocking with immediate privacy revocation.
class FriendProfileScreen extends ConsumerStatefulWidget {
  final String friendUid;
  final FriendProfile? initialFriend;

  const FriendProfileScreen({
    super.key,
    required this.friendUid,
    this.initialFriend,
  });

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  bool _isCreatingDrive = false;

  Future<void> _handleDriveTogether(FriendProfileDetails details) async {
    if (_isCreatingDrive) return;

    // 1. If already in active convoy or lobby with this friend, navigate directly
    final membership = details.activeConvoyMembership;
    if (membership != null) {
      if (membership.session.status == DriveTogetherStatus.lobby) {
        context.pop();
        return;
      }
      if (membership.session.status == DriveTogetherStatus.active) {
        context.push(AppRoutes.liveDrive);
        return;
      }
    }

    // 2. Select mode (Just Drive vs Choose Destination)
    final mode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF14161B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Drive Together with ${details.profile.displayName}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Choose how your convoy drives:',
                style: TextStyle(color: Color(0xFF8E8E93), fontSize: 13),
              ),
              const SizedBox(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF222630),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.navigation_rounded,
                    color: Color(0xFFE5A93C),
                  ),
                ),
                title: const Text(
                  'Just Drive',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                subtitle: const Text(
                  'Cruise freely together without a fixed destination',
                  style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                ),
                onTap: () => Navigator.pop(ctx, 'just_drive'),
              ),
              const Divider(color: Color(0xFF27272A), height: 24),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF222630),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.place_rounded,
                    color: Color(0xFF4ADE80),
                  ),
                ),
                title: const Text(
                  'Set Shared Destination',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                subtitle: const Text(
                  'Search place or address to track convoy arrival',
                  style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                ),
                onTap: () => Navigator.pop(ctx, 'destination'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );

    if (mode == null) return;

    DriveTogetherDestination? destination;
    if (mode == 'destination') {
      if (!mounted) return;
      destination = await DestinationSearchSheet.show(context);
      if (destination == null && mode != 'just_drive') return;
    }

    setState(() => _isCreatingDrive = true);
    try {
      await ref.read(driveTogetherRepositoryProvider).createSession([
        widget.friendUid,
      ], destination: destination);
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Lobby created with ${details.profile.displayName}',
        icon: Icons.check_circle_rounded,
      );
      // Return to friends surface showing active lobby
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        message: userFriendlyErrorMessage(e),
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _isCreatingDrive = false);
    }
  }

  Future<void> _handleRemoveFriend(FriendProfileDetails details) async {
    final confirm = await showAppConfirmDialog(
      context,
      title: 'Remove Friend',
      message:
          'Are you sure you want to remove ${details.profile.displayName}? You will no longer see each other’s live driving status.',
      confirmLabel: 'Remove',
      isDestructive: true,
    );

    if (confirm != true) return;

    try {
      await ref.read(friendServiceProvider).remove(widget.friendUid);
      ref.invalidate(friendsProvider);
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Removed ${details.profile.displayName}',
        icon: Icons.person_remove_rounded,
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Couldn\'t remove this friend. Please try again.',
        icon: Icons.error_outline_rounded,
      );
    }
  }

  Future<void> _handleReportUser(FriendProfileDetails details) async {
    const reasons = [
      'Harassment or bullying',
      'Inappropriate profile or avatar',
      'Spam',
      'Impersonation',
      'Other',
    ];
    var selected = reasons.first;

    final reason = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF0F1117),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Report ${details.profile.displayName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Our team reviews every report. This driver won\'t be notified.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (v) => setSheetState(() => selected = v!),
                  child: Column(
                    children: [
                      for (final option in reasons)
                        RadioListTile<String>(
                          value: option,
                          activeColor: const Color(0xFFE5A93C),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            option,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF453A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, selected),
                    child: const Text(
                      'SUBMIT REPORT',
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
      ),
    );

    if (reason == null || !mounted) return;

    try {
      await ref
          .read(friendServiceProvider)
          .report(widget.friendUid, reason: reason);
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Report submitted. Thanks for helping keep TripRank safe.',
        icon: Icons.flag_rounded,
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Failed to submit report: $e',
        icon: Icons.error_outline_rounded,
      );
    }
  }

  Future<void> _handleBlockUser(FriendProfileDetails details) async {
    final confirm = await showAppConfirmDialog(
      context,
      title: 'Block Driver',
      message:
          'Block ${details.profile.displayName}? They will not be able to send invites, search your profile, or view your live presence.',
      confirmLabel: 'Block',
      isDestructive: true,
    );

    if (confirm != true) return;

    try {
      await ref.read(friendServiceProvider).block(widget.friendUid);
      ref.invalidate(friendsProvider);
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Blocked ${details.profile.displayName}',
        icon: Icons.block_rounded,
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Failed to block driver: $e',
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    final detailsAsync = ref.watch(
      friendProfileDetailsProvider(widget.friendUid),
    );
    final details = detailsAsync.valueOrNull;

    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      appBar: AppBar(
        backgroundColor: const Color(0xFF080808),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
          ),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Friend Profile',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        actions: [
          if (details != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz_rounded, color: Colors.white70),
              color: const Color(0xFF1B1B1E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFF27272A)),
              ),
              onSelected: (val) {
                if (val == 'remove') _handleRemoveFriend(details);
                if (val == 'block') _handleBlockUser(details);
                if (val == 'report') _handleReportUser(details);
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                  value: 'remove',
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_remove_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Remove Friend',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      Icon(Icons.flag_rounded, color: Colors.white70, size: 20),
                      SizedBox(width: 12),
                      Text(
                        'Report Driver',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'block',
                  child: Row(
                    children: [
                      Icon(
                        Icons.block_rounded,
                        color: Color(0xFFFF453A),
                        size: 20,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Block Driver',
                        style: TextStyle(color: Color(0xFFFF453A)),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            const SizedBox.shrink(),
        ],
      ),
      body: details != null
          ? _buildProfileContent(details, unit)
          : detailsAsync.when(
              data: (data) => _buildProfileContent(data, unit),
              loading: () => const Center(
                child: CircularProgressIndicator(color: Color(0xFFE5A93C)),
              ),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.person_off_rounded,
                        size: 48,
                        color: Colors.white38,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Driver Profile Unavailable',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        err.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildProfileContent(FriendProfileDetails details, UnitState unit) {
    final activeFromProvider = ref.watch(activeDriveTogetherSessionProvider);
    final membership =
        (activeFromProvider != null &&
            activeFromProvider.session.participantIds.contains(
              widget.friendUid,
            ))
        ? activeFromProvider
        : details.activeConvoyMembership;
    final inLobby = membership?.session.status == DriveTogetherStatus.lobby;
    final inActiveDrive =
        membership?.session.status == DriveTogetherStatus.active;

    final primaryActionLabel = inLobby
        ? 'VIEW LOBBY'
        : inActiveDrive
        ? 'VIEW DRIVE'
        : 'DRIVE TOGETHER';

    final primaryActionIcon = inLobby
        ? Icons.meeting_room_rounded
        : inActiveDrive
        ? Icons.navigation_rounded
        : Icons.group_add_rounded;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Avatar & Online Badge ──
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1B1B1E),
                  border: Border.all(
                    color: details.isDrivingNow
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF27272A),
                    width: 2.5,
                  ),
                ),
                child: Center(
                  child: details.profile.avatarId.isNotEmpty
                      ? AvatarImage.fromId(details.profile.avatarId, size: 90)
                      : Text(
                          details.profile.displayName.isNotEmpty
                              ? details.profile.displayName[0].toUpperCase()
                              : 'D',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
              Positioned(
                bottom: 4,
                right: 4,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: details.isDrivingNow
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF636366),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF080808),
                      width: 3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Display Name & Driving Status ──
          Text(
            details.profile.displayName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: details.isDrivingNow
                  ? const Color(0x224ADE80)
                  : const Color(0xFF1B1B1E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: details.isDrivingNow
                    ? const Color(0x554ADE80)
                    : const Color(0xFF27272A),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: details.isDrivingNow
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF8E8E93),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  details.isDrivingNow ? 'Driving Now' : 'Parked',
                  style: TextStyle(
                    color: details.isDrivingNow
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF8E8E93),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          // ── Vehicle Badge (If Available) ──
          if (details.hasVehicle) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF14161B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF27272A)),
              ),
              child: Text(
                details.vehicleLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),

          // ── Canonical Driver Index Gauge Card ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
            decoration: BoxDecoration(
              color: const Color(0xFF12141A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF27272A), width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFF261E14),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFFE5A93C),
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      details.driverIndex != null
                          ? '${details.driverIndex!.round()}'
                          : '--',
                      style: const TextStyle(
                        color: Color(0xFFE5A93C),
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DRIVER INDEX',
                        style: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        details.driverIndex != null
                            ? (details.grade != null
                                  ? 'Grade ${details.grade} • Driving Quality'
                                  : 'Canonical Driving Score')
                            : 'No verified score yet',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Driving Stats Row ──
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF12141A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF27272A)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'TRIPS',
                    value: '${details.totalTrips}',
                  ),
                ),
                Container(width: 1, height: 40, color: const Color(0xFF27272A)),
                Expanded(
                  child: _StatTile(
                    label: 'DISTANCE',
                    value: unit.formatDistance(details.totalDistanceKm),
                  ),
                ),
                Container(width: 1, height: 40, color: const Color(0xFF27272A)),
                Expanded(
                  child: _StatTile(
                    label: 'CONVOYS',
                    value: '${details.sharedDrivesCount}',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // ── Actions ──
          if (!details.isFriend) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1F1818),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF382323)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.person_off_rounded,
                    color: Colors.white54,
                    size: 20,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Not on Friends List',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: _isCreatingDrive
                  ? null
                  : () => _handleDriveTogether(details),
              icon: _isCreatingDrive
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Icon(primaryActionIcon, size: 20),
              label: Text(
                primaryActionLabel,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5A93C),
                foregroundColor: Colors.black,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
          const SizedBox(height: 32),

          // ── Shared Drives Section ──
          Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 18,
                color: Color(0xFFE5A93C),
              ),
              const SizedBox(width: 8),
              const Text(
                'SHARED DRIVES TOGETHER',
                style: TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              if (details.sharedSessions.isNotEmpty)
                Text(
                  '${details.sharedSessions.length}',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (details.sharedSessions.isEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF101217),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF202228)),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.directions_car_rounded,
                    size: 36,
                    color: Colors.white24,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No shared drives yet',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Start a convoy to compare driving smoothness & scores',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                  ),
                ],
              ),
            ),
          ] else ...[
            for (final session in details.sharedSessions) ...[
              _SharedDriveCard(session: session),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
      ],
    );
  }
}

class _SharedDriveCard extends StatelessWidget {
  final DriveTogetherSession session;

  const _SharedDriveCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final title = session.destination?.name ?? 'Convoy Drive';
    final dateStr = session.startedAt != null
        ? DateFormat('MMM d, yyyy • h:mm a').format(session.startedAt!)
        : 'Drive Together';

    return InkWell(
      onTap: () =>
          context.push('${AppRoutes.driveTogetherRecap}/${session.id}'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF14161B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF27272A)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF222630),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.group_rounded,
                color: Color(0xFFE5A93C),
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: const TextStyle(
                      color: Color(0xFF8E8E93),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}
