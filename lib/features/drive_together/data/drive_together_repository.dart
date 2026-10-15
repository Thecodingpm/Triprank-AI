import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

class DriveTogetherMembership {
  final DriveTogetherSession session;
  final DriveTogetherParticipant participant;

  const DriveTogetherMembership({
    required this.session,
    required this.participant,
  });

  bool get isIncomingInvite =>
      participant.state == DriveTogetherParticipantState.invited;
}

List<FriendPresence> filterDriveTogetherPresence({
  required Iterable<FriendPresence> presence,
  required Iterable<DriveTogetherParticipant> participants,
}) {
  final activeIds = participants
      .where((participant) => participant.isGroupActive)
      .map((participant) => participant.userId)
      .toSet();
  return presence
      .where((friend) => activeIds.contains(friend.uid))
      .toList(growable: false);
}

class DriveTogetherRepository {
  final FirebaseAuth? _customAuth;
  final FirebaseFirestore? _customFirestore;
  final TrustedBackend _backend;

  DriveTogetherRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    TrustedBackend? backend,
  }) : _customAuth = auth,
       _customFirestore = firestore,
       _backend = backend ?? TrustedBackend();

  FirebaseAuth get _auth => _customAuth ?? FirebaseAuth.instance;
  FirebaseFirestore get _firestore =>
      _customFirestore ?? FirebaseFirestore.instance;

  String get currentUid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to Drive Together.');
    return uid;
  }

  bool _isCreatingSession = false;
  final Map<String, Future<void>> _mutationsInFlight = {};

  Future<DriveTogetherSession> createSession(
    Iterable<String> friendIds, {
    bool allowLateJoin = true,
    DriveTogetherDestination? destination,
  }) async {
    if (_isCreatingSession) {
      throw const BackendException(
        message: 'A lobby creation is already in progress.',
        code: 'already_creating',
      );
    }
    _isCreatingSession = true;
    try {
      final unique = friendIds.where((id) => id != currentUid).toSet().toList();
      final result = await _backend.call('driveTogether', {
        'action': 'create',
        'friendIds': unique,
        'allowLateJoin': allowLateJoin,
        if (destination != null) 'destination': destination.toMap(),
      });
      return DriveTogetherSession.fromMap(
        result,
        result['id'] as String? ?? '',
      );
    } finally {
      _isCreatingSession = false;
    }
  }

  Future<void> acceptInvite(String sessionId) => _mutate('accept', sessionId);
  Future<void> declineInvite(String sessionId) => _mutate('decline', sessionId);
  Future<void> setReady(String sessionId, bool ready) =>
      _mutate('ready', sessionId, {'ready': ready});
  Future<void> startSession(String sessionId) => _mutate('start', sessionId);
  Future<void> setDestination(
    String sessionId,
    DriveTogetherDestination? destination,
  ) => _mutate('setDestination', sessionId, {
    'destination': destination?.toMap(),
  });
  Future<void> markDriving(String sessionId, {required String tripId}) =>
      _mutate('driving', sessionId, {'tripId': tripId});
  Future<void> markArrived(String sessionId) => _mutate('arrived', sessionId);
  Future<void> finishPersonalTrip(
    String sessionId, {
    required String tripId,
    DriveTogetherTripSummary? summary,
  }) => _mutate('finish', sessionId, {
    'tripId': tripId,
    if (summary != null) 'summary': summary.toMap(),
  });
  Future<void> submitTripSummary(
    String sessionId, {
    required String tripId,
    required DriveTogetherTripSummary summary,
  }) => _mutate('submitSummary', sessionId, {
    'tripId': tripId,
    'summary': summary.toMap(),
  });
  Future<void> leaveSession(String sessionId) => _mutate('leave', sessionId);
  Future<void> cancelSession(String sessionId) => _mutate('cancel', sessionId);

  Future<void> _mutate(
    String action,
    String sessionId, [
    Map<String, dynamic> extra = const {},
  ]) {
    final key = '$sessionId:$action';
    final existing = _mutationsInFlight[key];
    if (existing != null) return existing;

    final operation = _performMutation(action, sessionId, extra);
    _mutationsInFlight[key] = operation;
    return operation.whenComplete(() {
      if (identical(_mutationsInFlight[key], operation)) {
        _mutationsInFlight.remove(key);
      }
    });
  }

  Future<void> _performMutation(
    String action,
    String sessionId,
    Map<String, dynamic> extra,
  ) async {
    await _backend.call('driveTogether', {
      'action': action,
      'sessionId': sessionId,
      ...extra,
    });
  }

  Stream<DriveTogetherSession?> watchSession(String sessionId) => _firestore
      .collection('driveTogetherSessions')
      .doc(sessionId)
      .snapshots()
      .map(
        (snapshot) => snapshot.exists
            ? DriveTogetherSession.fromMap(snapshot.data()!, snapshot.id)
            : null,
      );

  Stream<List<DriveTogetherParticipant>> watchParticipants(String sessionId) =>
      _firestore
          .collection('driveTogetherSessions')
          .doc(sessionId)
          .collection('participants')
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (document) =>
                      DriveTogetherParticipant.fromMap(document.data()),
                )
                .toList(growable: false),
          );

  /// Restores lobby/active membership and incoming invites after restart.
  /// The only query is scoped by the caller's UID, matching security rules.
  Stream<List<DriveTogetherMembership>> watchMyMemberships() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    late StreamController<List<DriveTogetherMembership>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sessionSub;
    final participantSubs =
        <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};
    final sessions = <String, DriveTogetherSession>{};
    final participants = <String, DriveTogetherParticipant>{};

    void emit() {
      if (controller.isClosed) return;
      final memberships = <DriveTogetherMembership>[];
      for (final entry in sessions.entries) {
        final participant = participants[entry.key];
        if (participant == null) continue;
        memberships.add(
          DriveTogetherMembership(
            session: entry.value,
            participant: participant,
          ),
        );
      }
      memberships.sort((a, b) {
        final left = a.session.createdAt?.millisecondsSinceEpoch ?? 0;
        final right = b.session.createdAt?.millisecondsSinceEpoch ?? 0;
        return right.compareTo(left);
      });
      controller.add(memberships);
    }

    void subscribeParticipant(String sessionId) {
      if (participantSubs.containsKey(sessionId)) return;
      participantSubs[sessionId] = _firestore
          .collection('driveTogetherSessions')
          .doc(sessionId)
          .collection('participants')
          .doc(uid)
          .snapshots()
          .listen((snapshot) {
            final data = snapshot.data();
            if (data == null) {
              participants.remove(sessionId);
            } else {
              participants[sessionId] = DriveTogetherParticipant.fromMap(data);
            }
            emit();
          }, onError: controller.addError);
    }

    controller = StreamController<List<DriveTogetherMembership>>(
      onListen: () {
        sessionSub = _firestore
            .collection('driveTogetherSessions')
            .where('participantIds', arrayContains: uid)
            .snapshots()
            .listen((snapshot) {
              final seen = <String>{};
              for (final document in snapshot.docs) {
                seen.add(document.id);
                sessions[document.id] = DriveTogetherSession.fromMap(
                  document.data(),
                  document.id,
                );
                subscribeParticipant(document.id);
              }
              final removed = sessions.keys
                  .where((id) => !seen.contains(id))
                  .toList(growable: false);
              for (final id in removed) {
                sessions.remove(id);
                participants.remove(id);
                participantSubs.remove(id)?.cancel();
              }
              emit();
            }, onError: controller.addError);
      },
      onCancel: () async {
        await sessionSub?.cancel();
        for (final subscription in participantSubs.values) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }
}

final driveTogetherRepositoryProvider = Provider<DriveTogetherRepository>(
  (ref) => DriveTogetherRepository(backend: ref.watch(trustedBackendProvider)),
);

final driveTogetherAuthUidProvider = StreamProvider<String?>(
  (ref) => FirebaseAuth.instance.authStateChanges().map((user) => user?.uid),
);

final driveTogetherMembershipsProvider =
    StreamProvider<List<DriveTogetherMembership>>((ref) {
      ref.watch(driveTogetherAuthUidProvider);
      return ref.watch(driveTogetherRepositoryProvider).watchMyMemberships();
    });

bool get driveTogetherEnabled => AppConstants.driveTogetherEnabled;

final activeDriveTogetherSessionProvider = Provider<DriveTogetherMembership?>((
  ref,
) {
  if (!driveTogetherEnabled) return null;
  final memberships =
      ref.watch(driveTogetherMembershipsProvider).valueOrNull ?? const [];
  for (final membership in memberships) {
    if (membership.session.isRelevant && membership.participant.isGroupActive) {
      return membership;
    }
  }
  return null;
});

final driveTogetherSessionProvider =
    StreamProvider.family<DriveTogetherSession?, String>((ref, sessionId) {
      return ref.watch(driveTogetherRepositoryProvider).watchSession(sessionId);
    });

final driveTogetherParticipantsProvider =
    StreamProvider.family<List<DriveTogetherParticipant>, String>(
      (ref, sessionId) => ref
          .watch(driveTogetherRepositoryProvider)
          .watchParticipants(sessionId),
    );
