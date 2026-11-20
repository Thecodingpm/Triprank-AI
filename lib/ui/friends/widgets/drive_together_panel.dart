import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/destination_search_sheet.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

class DriveTogetherPanel extends ConsumerWidget {
  final List<FriendProfile> friends;

  const DriveTogetherPanel({super.key, required this.friends});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(driveTogetherMembershipsProvider);
    final values = memberships.valueOrNull ?? const <DriveTogetherMembership>[];
    final invites = values.where((item) => item.isIncomingInvite).toList();
    final activeSessions = values
        .where(
          (item) => item.session.isRelevant && item.participant.isGroupActive,
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (memberships.hasError)
          _message('Couldn\'t load Drive Together. Tap to retry.', () {
            ref.invalidate(driveTogetherMembershipsProvider);
          })
        else if (memberships.isLoading)
          _message('Loading Drive Together…', null, loading: true),
        for (final invite in invites) ...[
          _InviteCard(
            invite: invite,
            hostName: _participantName(invite.session.hostUserId, '', friends),
            friends: friends,
          ),
          const SizedBox(height: 10),
        ],
        for (final activeSession in activeSessions) ...[
          _CurrentSessionCard(membership: activeSession, friends: friends),
          const SizedBox(height: 10),
        ],
        if (activeSessions.isEmpty &&
            values.any(
              (item) => item.session.status == DriveTogetherStatus.completed,
            )) ...[
          _RecentCompletedDriveCard(
            membership: values.firstWhere(
              (item) => item.session.status == DriveTogetherStatus.completed,
            ),
            friends: friends,
          ),
          const SizedBox(height: 10),
        ],
        if (activeSessions.isEmpty)
          OutlinedButton.icon(
            onPressed: friends.isEmpty
                ? null
                : () => _showFriendPicker(context, ref, friends),
            icon: const Icon(Icons.directions_car_filled_rounded, size: 18),
            label: const Text('Drive Together'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
              backgroundColor: const Color(0xFF181B22),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
      ],
    );
  }

  Widget _message(String text, VoidCallback? onTap, {bool loading = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading) ...[
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 9),
            ],
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showDriveTogetherSheet(
  BuildContext context,
  WidgetRef ref,
  List<FriendProfile> friends,
) => _showFriendPicker(context, ref, friends);

Future<void> _showFriendPicker(
  BuildContext rootContext,
  WidgetRef ref,
  List<FriendProfile> friends,
) async {
  final selected = <String>{};
  DriveTogetherDestination? destination;
  var saving = false;
  await showModalBottomSheet<void>(
    context: rootContext,
    backgroundColor: const Color(0xFF111318),
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Drive Together',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select friends to invite.',
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 14),
              // Optional Destination Picker
              GestureDetector(
                onTap: saving
                    ? null
                    : () async {
                        final chosen = await DestinationSearchSheet.show(
                          sheetContext,
                          currentDestination: destination,
                        );
                        setState(() => destination = chosen);
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181B22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: destination != null
                          ? const Color(0xFF4DB8FF).withValues(alpha: 0.4)
                          : Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        destination != null
                            ? Icons.location_on_rounded
                            : Icons.add_location_alt_outlined,
                        color: destination != null
                            ? const Color(0xFF4DB8FF)
                            : Colors.white60,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          destination != null
                              ? destination!.name
                              : 'Choose destination (Optional)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: destination != null
                                ? Colors.white
                                : Colors.white60,
                            fontSize: 13,
                            fontWeight: destination != null
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (destination != null)
                        GestureDetector(
                          onTap: saving
                              ? null
                              : () => setState(() => destination = null),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white54,
                            size: 16,
                          ),
                        )
                      else
                        const Text(
                          'Just Drive',
                          style: TextStyle(
                            color: Colors.white38,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: friends.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final friend = friends[index];
                    final isSelected = selected.contains(friend.uid);
                    return GestureDetector(
                      onTap: saving
                          ? null
                          : () => setState(() {
                              if (isSelected) {
                                selected.remove(friend.uid);
                              } else {
                                selected.add(friend.uid);
                              }
                            }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF181B22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.5)
                                : Colors.white.withValues(alpha: 0.06),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipOval(
                              child: AvatarImage(
                                avatarId: friend.avatarId,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                friend.displayName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              color: isSelected ? Colors.white : Colors.white38,
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: selected.isEmpty || saving
                    ? null
                    : () async {
                        setState(() => saving = true);
                        try {
                          final session = await ref
                              .read(driveTogetherRepositoryProvider)
                              .createSession(
                                selected,
                                destination: destination,
                              );
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                          // Go straight into the lobby instead of leaving
                          // the user back on the Friends list wondering
                          // what happened — they shouldn't have to notice
                          // and tap a separate "Open" button to see the
                          // session they just created.
                          if (rootContext.mounted) {
                            await _showLobby(
                              rootContext,
                              ref,
                              session.id,
                              friends,
                            );
                          }
                        } catch (error) {
                          if (sheetContext.mounted) {
                            setState(() => saving = false);
                            _showError(sheetContext, error);
                          }
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(50),
                ),
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : Text(
                        destination != null
                            ? 'Start Lobby to ${destination!.name.split(',').first}'
                            : (selected.isEmpty
                                  ? 'Start Lobby'
                                  : (selected.length == 1
                                        ? 'Start Lobby (Just Drive)'
                                        : 'Start Lobby with ${selected.length} Friends')),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _InviteCard extends ConsumerStatefulWidget {
  final DriveTogetherMembership invite;
  final String hostName;
  final List<FriendProfile> friends;
  const _InviteCard({
    required this.invite,
    required this.hostName,
    required this.friends,
  });

  @override
  ConsumerState<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends ConsumerState<_InviteCard> {
  bool _isAccepting = false;
  bool _isDeclining = false;

  Future<void> _handleAccept() async {
    if (_isAccepting || _isDeclining) return;

    // Check if the user already has an active joined session
    final active = ref.read(activeDriveTogetherSessionProvider);
    if (active != null && active.session.id != widget.invite.session.id) {
      final leaveAndJoin = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1B1B1E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF27272A)),
          ),
          title: const Text(
            'Leave Current Session?',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          content: Text(
            'You are already in an open Drive Together session. Leave it and accept the invitation from ${widget.hostName}?',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5A93C),
                foregroundColor: Colors.black,
              ),
              child: const Text('Leave & Accept'),
            ),
          ],
        ),
      );

      if (leaveAndJoin != true || !mounted) return;

      setState(() => _isAccepting = true);
      try {
        await ref
            .read(driveTogetherRepositoryProvider)
            .leaveSession(active.session.id);
        if (!mounted) return;
        await ref
            .read(driveTogetherRepositoryProvider)
            .acceptInvite(widget.invite.session.id);
        if (mounted) {
          await _showLobby(
            context,
            ref,
            widget.invite.session.id,
            widget.friends,
          );
        }
      } catch (error) {
        if (mounted) _showError(context, error);
      } finally {
        if (mounted) setState(() => _isAccepting = false);
      }
      return;
    }

    setState(() => _isAccepting = true);
    try {
      await ref
          .read(driveTogetherRepositoryProvider)
          .acceptInvite(widget.invite.session.id);
      // Drop straight into the lobby — same reasoning as the host's "Start
      // Lobby" flow: don't make the user hunt for a separate "Open" tap
      // right after the action that was supposed to bring them here.
      if (mounted) {
        await _showLobby(
          context,
          ref,
          widget.invite.session.id,
          widget.friends,
        );
      }
    } catch (error) {
      if (mounted) _showError(context, error);
    } finally {
      if (mounted) setState(() => _isAccepting = false);
    }
  }

  Future<void> _handleDecline() async {
    if (_isAccepting || _isDeclining) return;
    setState(() => _isDeclining = true);
    try {
      await ref
          .read(driveTogetherRepositoryProvider)
          .declineInvite(widget.invite.session.id);
    } catch (error) {
      if (mounted) _showError(context, error);
    } finally {
      if (mounted) setState(() => _isDeclining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isAccepting || _isDeclining;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DRIVE TOGETHER INVITE',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            widget.invite.session.destination != null
                ? '${widget.hostName} invited you to Drive Together to ${widget.invite.session.destination!.name.split(',').first}'
                : '${widget.hostName} invited you to Drive Together',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: busy ? null : _handleDecline,
                  style: TextButton.styleFrom(foregroundColor: Colors.white54),
                  child: _isDeclining
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white54,
                          ),
                        )
                      : const Text('Decline'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : _handleAccept,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                  child: _isAccepting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CurrentSessionCard extends ConsumerWidget {
  final DriveTogetherMembership membership;
  final List<FriendProfile> friends;

  const _CurrentSessionCard({required this.membership, required this.friends});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = membership.session;
    final destText = session.destination != null
        ? '📍 ${session.destination!.name.split(',').first}'
        : (session.status == DriveTogetherStatus.lobby
              ? 'Lobby · ${membership.participant.state.name}'
              : 'Active drive (Just Drive)');

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showLobby(context, ref, membership.session.id, friends),
      child: _card(
        child: Row(
          children: [
            const Icon(Icons.group_rounded, color: Colors.white70),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Drive Together',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    destText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showLobby(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
  List<FriendProfile> friends,
) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF111318),
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _DriveTogetherLobby(sessionId: sessionId, friends: friends),
  );
}

class _DriveTogetherLobby extends ConsumerStatefulWidget {
  final String sessionId;
  final List<FriendProfile> friends;

  const _DriveTogetherLobby({required this.sessionId, required this.friends});

  @override
  ConsumerState<_DriveTogetherLobby> createState() =>
      _DriveTogetherLobbyState();
}

class _DriveTogetherLobbyState extends ConsumerState<_DriveTogetherLobby> {
  String? _busyAction;

  Future<void> _runAction(
    String action,
    Future<void> Function() operation, {
    bool closeOnSuccess = false,
  }) async {
    if (_busyAction != null) return;
    setState(() => _busyAction = action);
    try {
      await operation();
      if (closeOnSuccess && mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) _showError(context, error);
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Widget _actionLabel(
    String action,
    String label, {
    Color color = Colors.white,
  }) {
    if (_busyAction != action) return Text(label);
    return SizedBox(
      width: 17,
      height: 17,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionId = widget.sessionId;
    final friends = widget.friends;
    final sessionState = ref.watch(driveTogetherSessionProvider(sessionId));
    final participantsState = ref.watch(
      driveTogetherParticipantsProvider(sessionId),
    );
    final session = sessionState.valueOrNull;
    final participants = participantsState.valueOrNull ?? const [];
    final repository = ref.read(driveTogetherRepositoryProvider);
    final uid = repository.currentUid;
    DriveTogetherParticipant? me;
    for (final participant in participants) {
      if (participant.userId == uid) {
        me = participant;
        break;
      }
    }
    final currentParticipant = me;
    final recording = ref.watch(tripRecordingProvider);

    if (session == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator(color: Colors.white)),
        ),
      );
    }
    final isHost = session.hostUserId == uid;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              session.status == DriveTogetherStatus.active
                  ? 'Drive Together is active'
                  : 'Drive Together lobby',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            // Destination Badge & Host Change Control
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF14171E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: session.destination != null
                      ? const Color(0xFF4DB8FF).withValues(alpha: 0.25)
                      : Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    session.destination != null
                        ? Icons.location_on_rounded
                        : Icons.directions_car_rounded,
                    color: session.destination != null
                        ? const Color(0xFF4DB8FF)
                        : Colors.white60,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      session.destination != null
                          ? session.destination!.name
                          : 'Just Drive Together',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isHost && session.status == DriveTogetherStatus.lobby)
                    GestureDetector(
                      onTap: _busyAction != null
                          ? null
                          : () async {
                              final nextDest =
                                  await DestinationSearchSheet.show(
                                    context,
                                    currentDestination: session.destination,
                                  );
                              if (context.mounted) {
                                await _runAction(
                                  'destination',
                                  () => repository.setDestination(
                                    sessionId,
                                    nextDest,
                                  ),
                                );
                              }
                            },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Change',
                          style: TextStyle(
                            color: Color(0xFF4DB8FF),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: participants.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final participant = participants[index];
                  final statusColor = switch (participant.state) {
                    DriveTogetherParticipantState.ready ||
                    DriveTogetherParticipantState.driving ||
                    DriveTogetherParticipantState.arrived => const Color(
                      0xFF4ADE80,
                    ),
                    DriveTogetherParticipantState.left ||
                    DriveTogetherParticipantState.declined => const Color(
                      0xFFFF7B7B,
                    ),
                    _ => Colors.white38,
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14171E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipOval(
                          child: AvatarImage(
                            avatarId: _participantAvatarId(
                              participant.userId,
                              uid,
                              friends,
                            ),
                            size: 30,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _participantName(participant.userId, uid, friends),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            participant.state.name.toUpperCase(),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            // "I'm ready" is the one thing everyone (host included) needs to
            // tap — the session auto-starts the moment every active
            // participant is ready (server-side), so there is no separate
            // required "Start" step in the normal case.
            if (session.status == DriveTogetherStatus.lobby &&
                currentParticipant != null &&
                currentParticipant.state !=
                    DriveTogetherParticipantState.invited)
              FilledButton(
                onPressed: _busyAction != null
                    ? null
                    : () => _runAction(
                        'ready',
                        () => repository.setReady(
                          sessionId,
                          currentParticipant.state !=
                              DriveTogetherParticipantState.ready,
                        ),
                      ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                child: _actionLabel(
                  'ready',
                  currentParticipant.state ==
                          DriveTogetherParticipantState.ready
                      ? 'Not ready'
                      : 'I\'m ready',
                  color: Colors.black,
                ),
              ),
            // Host-only fallback for when someone is stalling — only shown
            // once there's actually a straggler to override, not alongside
            // "I'm ready" as if it were a second required step.
            if (session.status == DriveTogetherStatus.lobby &&
                isHost &&
                participants.any(
                  (p) =>
                      p.state != DriveTogetherParticipantState.ready &&
                      p.state != DriveTogetherParticipantState.driving &&
                      p.state != DriveTogetherParticipantState.arrived &&
                      p.state != DriveTogetherParticipantState.left &&
                      p.state != DriveTogetherParticipantState.declined &&
                      p.userId != uid,
                )) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busyAction != null
                    ? null
                    : () => _runAction(
                        'start',
                        () => repository.startSession(sessionId),
                      ),
                style: TextButton.styleFrom(foregroundColor: Colors.white60),
                child: _actionLabel(
                  'start',
                  'Start anyway, without waiting',
                  color: Colors.white60,
                ),
              ),
            ],
            if (session.status == DriveTogetherStatus.active)
              FilledButton(
                onPressed: () =>
                    _startOrOpenTrip(context, ref, session, recording),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                child: Text(
                  recording.status == RecordingState.idle
                      ? 'Start my trip'
                      : 'Open Live Drive',
                ),
              ),
            TextButton(
              onPressed: _busyAction != null
                  ? null
                  : () {
                      final action =
                          session.status == DriveTogetherStatus.lobby && isHost
                          ? 'cancel'
                          : 'leave';
                      _runAction(
                        action,
                        () => action == 'cancel'
                            ? repository.cancelSession(sessionId)
                            : repository.leaveSession(sessionId),
                        closeOnSuccess: true,
                      );
                    },
              style: TextButton.styleFrom(foregroundColor: Colors.white54),
              child: _actionLabel(
                session.status == DriveTogetherStatus.lobby && isHost
                    ? 'cancel'
                    : 'leave',
                session.status == DriveTogetherStatus.lobby && isHost
                    ? 'Cancel session'
                    : 'Leave Drive Together',
                color: Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _startOrOpenTrip(
  BuildContext context,
  WidgetRef ref,
  DriveTogetherSession session,
  TripRecordingState recording,
) async {
  try {
    if (recording.status == RecordingState.idle) {
      await ref
          .read(tripRecordingProvider.notifier)
          .startTrip(driveTogetherSessionId: session.id);
      final trip = ref.read(tripRecordingProvider).currentTrip;
      if (trip == null) throw StateError('Trip recording could not start.');
      await ref
          .read(driveTogetherRepositoryProvider)
          .markDriving(session.id, tripId: trip.id);
    }
    if (context.mounted) {
      Navigator.pop(context);
      context.go(AppRoutes.liveDrive);
    }
  } catch (error) {
    if (context.mounted) _showError(context, error);
  }
}

String _participantName(
  String uid,
  String currentUid,
  List<FriendProfile> friends,
) {
  if (uid == currentUid) return 'You';
  for (final friend in friends) {
    if (friend.uid == uid) return friend.displayName;
  }
  return 'Driver';
}

String _participantAvatarId(
  String uid,
  String currentUid,
  List<FriendProfile> friends,
) {
  for (final friend in friends) {
    if (friend.uid == uid) return friend.avatarId;
  }
  return 'img1';
}

Widget _card({required Widget child}) => Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: const Color(0xFF181B22),
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
  ),
  child: child,
);

void _showError(BuildContext context, Object error) {
  final message = userFriendlyErrorMessage(error);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF2B1D1D),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Text(
        message,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _RecentCompletedDriveCard extends StatelessWidget {
  final DriveTogetherMembership membership;
  final List<FriendProfile> friends;

  const _RecentCompletedDriveCard({
    required this.membership,
    required this.friends,
  });

  @override
  Widget build(BuildContext context) {
    final session = membership.session;
    final destination = session.destination;
    final title = destination != null ? destination.name : 'Convoy Drive';
    final count = session.participantIds.length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF13151D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF232734)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF272115),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.groups_rounded,
              color: Color(0xFFE5A93C),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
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
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Recent Drive • $count drivers',
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              context.push('${AppRoutes.driveTogetherRecap}/${session.id}');
            },
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF38BDF8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: const Text(
              'Recap →',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
