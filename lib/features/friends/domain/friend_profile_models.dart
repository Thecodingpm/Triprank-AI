import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';

/// Aggregated, privacy-safe detail model for an accepted friend.
///
/// Contains only public/aggregated metrics from the canonical leaderboard
/// summary, friendship metadata, and shared Drive Together activity.
/// Never loads full private trip documents or route coordinates.
class FriendProfileDetails {
  final FriendProfile profile;
  final double? driverIndex;
  final int totalTrips;
  final double totalDistanceKm;
  final String? vehicle;
  final String? vehicleEmoji;
  final String? grade;
  final bool isDrivingNow;
  final int sharedDrivesCount;
  final List<DriveTogetherSession> sharedSessions;
  final DriveTogetherMembership? activeConvoyMembership;
  final bool isFriend;

  const FriendProfileDetails({
    required this.profile,
    this.driverIndex,
    this.totalTrips = 0,
    this.totalDistanceKm = 0.0,
    this.vehicle,
    this.vehicleEmoji,
    this.grade,
    this.isDrivingNow = false,
    this.sharedDrivesCount = 0,
    this.sharedSessions = const [],
    this.activeConvoyMembership,
    this.isFriend = true,
  });

  bool get hasVehicle => vehicle != null && vehicle!.trim().isNotEmpty;
  String get vehicleLabel =>
      hasVehicle ? '${vehicleEmoji ?? '🏎️'} ${vehicle!.trim()}' : '';
}

class FriendProfileBaseSummary {
  final FriendProfile? fallbackProfile;
  final double? driverIndex;
  final int totalTrips;
  final double totalDistanceKm;
  final String? vehicle;
  final String? vehicleEmoji;
  final String? grade;
  final List<DriveTogetherSession> sharedSessions;

  const FriendProfileBaseSummary({
    this.fallbackProfile,
    this.driverIndex,
    this.totalTrips = 0,
    this.totalDistanceKm = 0.0,
    this.vehicle,
    this.vehicleEmoji,
    this.grade,
    this.sharedSessions = const [],
  });
}

/// Cached base summary for a friend (leaderboard document and shared completed sessions).
/// Does not rebuild on live presence pulses or live Drive Together status transitions.
final friendProfileBaseSummaryProvider =
    FutureProvider.family<FriendProfileBaseSummary, String>((
      ref,
      friendUid,
    ) async {
      final firestore = FirebaseFirestore.instance;
      final currentUid = FirebaseAuth.instance.currentUser?.uid;

      double? driverIndex;
      int totalTrips = 0;
      double totalDistanceKm = 0.0;
      String? vehicle;
      String? vehicleEmoji;
      String? grade;
      FriendProfile? fallbackProfile;

      // Fire both reads concurrently — they're independent — instead of paying
      // for two sequential round trips. Let failures propagate instead of
      // swallowing them: a permission-denied or network error used to leave the
      // UI silently showing all-zero stats with no indication anything failed;
      // the screen already has a proper error state (friend_profile_screen.dart)
      // that was never reachable because of that swallow.
      final leaderFuture = firestore
          .collection('leaderboard')
          .doc(friendUid)
          .get();
      final sessionsFuture = currentUid == null
          ? null
          : firestore
                .collection('driveTogetherSessions')
                .where('participantIds', arrayContains: currentUid)
                .where('status', isEqualTo: 'completed')
                .limit(20)
                .get();

      final leaderDoc = await leaderFuture;
      if (leaderDoc.exists) {
        final data = leaderDoc.data() ?? {};
        final scoreNum = data['driverScore'] as num?;
        if (scoreNum != null && scoreNum > 0 && !scoreNum.isNaN) {
          driverIndex = scoreNum.toDouble();
        }
        totalTrips = (data['totalTrips'] as num?)?.toInt() ?? 0;
        totalDistanceKm = (data['totalDistanceKm'] as num?)?.toDouble() ?? 0.0;
        vehicle = data['vehicle'] as String?;
        vehicleEmoji = data['vehicleEmoji'] as String?;
        grade = data['grade'] as String?;

        fallbackProfile = FriendProfile(
          uid: friendUid,
          displayName: data['displayName'] as String? ?? 'Driver',
          avatarId: data['avatarId'] as String? ?? 'img1',
          carMarkerId: data['carMarkerId'] as String?,
        );
      }

      final sharedSessions = <DriveTogetherSession>[];
      if (sessionsFuture != null) {
        final snap = await sessionsFuture;
        for (final doc in snap.docs) {
          final session = DriveTogetherSession.fromMap(doc.data(), doc.id);
          if (session.participantIds.contains(friendUid)) {
            sharedSessions.add(session);
          }
        }
      }

      return FriendProfileBaseSummary(
        fallbackProfile: fallbackProfile,
        driverIndex: driverIndex,
        totalTrips: totalTrips,
        totalDistanceKm: totalDistanceKm,
        vehicle: vehicle,
        vehicleEmoji: vehicleEmoji,
        grade: grade,
        sharedSessions: sharedSessions,
      );
    });

/// Provider fetching privacy-safe public details for a friend by UID.
/// Re-evaluates reactively with live presence and active convoys while keeping
/// the base profile cached so the UI does not trigger full-screen loading transitions.
final friendProfileDetailsProvider =
    FutureProvider.family<FriendProfileDetails, String>((ref, friendUid) async {
      final base = await ref.watch(
        friendProfileBaseSummaryProvider(friendUid).future,
      );

      // 1. Verify friendship state from friends stream
      final friends = ref.watch(friendsProvider).valueOrNull ?? const [];
      FriendProfile? friend = friends.cast<FriendProfile?>().firstWhere(
        (f) => f?.uid == friendUid,
        orElse: () => null,
      );

      final isFriend = friend != null;
      friend ??=
          base.fallbackProfile ??
          FriendProfile(
            uid: friendUid,
            displayName: 'Driver',
            avatarId: 'img1',
          );

      // 2. Live Presence (Driving Now status)
      bool isDrivingNow = false;
      if (isFriend) {
        final presences =
            ref.watch(friendPresenceProvider).valueOrNull ?? const [];
        isDrivingNow = presences.any((p) => p.uid == friendUid && p.isFresh);
      }

      // 3. Active Drive Together session membership
      DriveTogetherMembership? activeConvoyMembership;
      final activeMembership = ref.watch(activeDriveTogetherSessionProvider);
      if (activeMembership != null &&
          activeMembership.session.participantIds.contains(friendUid)) {
        activeConvoyMembership = activeMembership;
      }

      return FriendProfileDetails(
        profile: friend,
        driverIndex: base.driverIndex,
        totalTrips: base.totalTrips,
        totalDistanceKm: base.totalDistanceKm,
        vehicle: base.vehicle,
        vehicleEmoji: base.vehicleEmoji,
        grade: base.grade,
        isDrivingNow: isDrivingNow,
        sharedDrivesCount: base.sharedSessions.length,
        sharedSessions: base.sharedSessions,
        activeConvoyMembership: activeConvoyMembership,
        isFriend: isFriend,
      );
    });
