import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_recap_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

final driveTogetherRecapProvider =
    FutureProvider.family<DriveTogetherRecap?, String>((ref, sessionId) async {
  final session =
      await ref.watch(driveTogetherSessionProvider(sessionId).future);
  if (session == null) return null;

  final participants =
      await ref.watch(driveTogetherParticipantsProvider(sessionId).future);

  final friends = ref.watch(friendsProvider).valueOrNull ?? const [];
  final friendsByUid = {for (final f in friends) f.uid: f};

  String? currentUid;
  try {
    currentUid = ref.read(driveTogetherRepositoryProvider).currentUid;
  } catch (_) {}

  // Fetch local user's profile for display name & avatar
  String myDisplayName = 'You';
  String myAvatarId = 'img1';
  if (currentUid != null) {
    try {
      final name = await ref.read(userProfileServiceProvider).getDisplayName();
      if (name.trim().isNotEmpty) {
        myDisplayName = name.trim();
      }
      final avatar = await ref.read(userProfileServiceProvider).getAvatarId();
      if (avatar != null && avatar.isNotEmpty) {
        myAvatarId = avatar;
      }
    } catch (_) {}
  }

  final results = <DriveTogetherParticipantResult>[];

  for (final participant in participants) {
    // Only drivers who were part of the convoy (not uninvited / declined)
    if (participant.state == DriveTogetherParticipantState.declined ||
        participant.state == DriveTogetherParticipantState.invited) {
      continue;
    }

    final isMe = participant.userId == currentUid;
    String name = isMe ? myDisplayName : 'Driver';
    String avatar = isMe ? myAvatarId : 'img1';

    final friend = friendsByUid[participant.userId];
    if (friend != null) {
      name = friend.displayName;
      avatar = friend.avatarId;
    }

    final summary = participant.summary;
    double? driverIndex = summary?.driverIndex;
    double distanceKm = summary?.distanceKm ?? 0.0;
    Duration duration = Duration(seconds: summary?.durationSeconds ?? 0);
    double avgSpeed = summary?.averageSpeedKmh ?? 0.0;
    int hardBrakes = summary?.hardBrakingCount ?? 0;
    int hardAccels = summary?.hardAccelerationCount ?? 0;
    int hardCorners = summary?.hardCornerCount ?? 0;
    bool hasValidTrip = summary != null && (distanceKm > 0 || duration > Duration.zero);

    // If this is the current user and summary isn't on Firestore yet, check local SQLite
    if (isMe && !hasValidTrip && participant.tripId != null) {
      try {
        final localTrip = await ref
            .read(tripRepositoryProvider)
            .getTripById(participant.tripId!);
        if (localTrip != null && localTrip.analytics != null) {
          final analytics = localTrip.analytics!;
          driverIndex = analytics.overallScore;
          distanceKm = localTrip.distanceKm;
          duration = localTrip.duration;
          avgSpeed = analytics.avgSpeedKmh;
          hardBrakes = analytics.harshBrakingCount;
          hardAccels = analytics.harshAccelerationCount;
          hardCorners = analytics.sharpTurnCount;
          hasValidTrip = true;
        }
      } catch (_) {}
    }

    results.add(
      DriveTogetherParticipantResult(
        userId: participant.userId,
        tripId: participant.tripId,
        displayName: name,
        avatarId: avatar,
        driverIndex: driverIndex != null && driverIndex > 0 ? driverIndex : null,
        distanceKm: distanceKm,
        duration: duration,
        averageSpeedKmh: avgSpeed,
        hardBrakingCount: hardBrakes,
        hardAccelerationCount: hardAccels,
        hardCornerCount: hardCorners,
        state: participant.state,
        isArrived: participant.state == DriveTogetherParticipantState.arrived,
        isFinished: participant.state == DriveTogetherParticipantState.finished,
        hasValidTrip: hasValidTrip,
      ),
    );
  }

  // Sort results: Drivers with valid trips first, then by Driver Index descending
  results.sort((a, b) {
    if (a.hasValidTrip && !b.hasValidTrip) return -1;
    if (!a.hasValidTrip && b.hasValidTrip) return 1;
    final scoreA = a.driverIndex ?? 0;
    final scoreB = b.driverIndex ?? 0;
    return scoreB.compareTo(scoreA);
  });

  final highlights = deriveDriveTogetherHighlights(results);

  return DriveTogetherRecap(
    session: session,
    results: results,
    highlights: highlights,
  );
});
