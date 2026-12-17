import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Runs a canonical friendship mutation and treats the presence visibility
/// refresh as best-effort follow-up work. Once [mutation] commits, a later
/// refresh failure must never be reported as if the friendship write failed.
Future<T> runFriendshipMutation<T>({
  required Future<T> Function() mutation,
  required Future<void> Function() refreshPresence,
}) async {
  final result = await mutation();
  try {
    await refreshPresence();
  } catch (error) {
    debugPrint('Friend presence visibility refresh deferred: $error');
  }
  return result;
}

class FriendProfile {
  final String uid;
  final String displayName;
  final String avatarId;
  final String? carMarkerId;
  final String? requestId;
  // Only populated by searchPrefix() — the lowercase username doc id from the
  // `usernames` collection. Other call sites (accepted friends, requests)
  // never set this; the UI treats it as optional (no "@handle" shown).
  final String? username;

  const FriendProfile({
    required this.uid,
    required this.displayName,
    required this.avatarId,
    this.carMarkerId,
    this.requestId,
    this.username,
  });

  factory FriendProfile.fromMap(Map<String, dynamic> data) => FriendProfile(
    uid: data['uid'] as String? ?? '',
    displayName: data['displayName'] as String? ?? 'Driver',
    avatarId: data['avatarId'] as String? ?? 'img1',
    carMarkerId: data['carMarkerId'] as String?,
    requestId: data['requestId'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'displayName': displayName,
    'avatarId': avatarId,
  };
}

class FriendPresence {
  final String uid;
  final double latitude;
  final double longitude;
  final double heading;
  final double speedKmh;
  final DateTime updatedAt;

  const FriendPresence({
    required this.uid,
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.speedKmh,
    required this.updatedAt,
  });

  bool get isFresh =>
      DateTime.now().difference(updatedAt) < const Duration(seconds: 45);

  factory FriendPresence.fromMap(Map<String, dynamic> data) => FriendPresence(
    uid: data['uid'] as String? ?? '',
    latitude: (data['latitude'] as num?)?.toDouble() ?? 0,
    longitude: (data['longitude'] as num?)?.toDouble() ?? 0,
    heading: (data['heading'] as num?)?.toDouble() ?? 0,
    speedKmh: (data['speedKmh'] as num?)?.toDouble() ?? 0,
    updatedAt:
        (data['updatedAt'] as Timestamp?)?.toDate() ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

class _PendingPresence {
  final double latitude;
  final double longitude;
  final double heading;
  final double speedKmh;

  const _PendingPresence({
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.speedKmh,
  });
}

typedef FriendPresencePublish =
    Future<void> Function({
      required double latitude,
      required double longitude,
      required double heading,
      required double speedKmh,
    });

/// Coordinates the existing presence publisher with the trip lifecycle.
///
/// This deliberately owns no location stream or persistence. It only makes
/// sure a transition away from active recording queues a delete after any
/// in-flight publish.
class FriendPresenceLifecycleController {
  final FriendPresencePublish _publish;
  final Future<void> Function() _clear;
  Future<void> _operations = Future<void>.value();
  bool _hasPublishedPresence = false;

  FriendPresenceLifecycleController({
    required FriendPresencePublish publish,
    required Future<void> Function() clear,
  }) : _publish = publish,
       _clear = clear;

  bool get hasPublishedPresence => _hasPublishedPresence;

  void update({
    required bool shouldBeVisible,
    double? latitude,
    double? longitude,
    double? heading,
    double? speedKmh,
  }) {
    final hasLocation =
        latitude != null &&
        longitude != null &&
        heading != null &&
        speedKmh != null;
    if (shouldBeVisible && hasLocation) {
      _hasPublishedPresence = true;
      _enqueue(
        () => _publish(
          latitude: latitude,
          longitude: longitude,
          heading: heading,
          speedKmh: speedKmh,
        ),
      );
      return;
    }

    if (_hasPublishedPresence) {
      _hasPublishedPresence = false;
      _enqueue(_clear);
    }
  }

  Future<void> clear() {
    _hasPublishedPresence = false;
    return _enqueue(_clear);
  }

  Future<void> drain() => _operations;

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.catchError((_) {});
    return result;
  }
}

class FriendService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  FriendService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  Future<String> createInviteToken() async {
    final token = const Uuid().v4().replaceAll('-', '');
    final me = await _myProfile();
    await _firestore.collection('friend_invites').doc(token).set({
      'ownerUid': _uid,
      'ownerProfile': me.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(
        DateTime.now().add(const Duration(days: 30)),
      ),
    });
    return token;
  }

  Future<bool> redeemInviteToken(String token) async {
    final inviteRef = _firestore.collection('friend_invites').doc(token);
    return runFriendshipMutation<bool>(
      mutation: () => _firestore.runTransaction((transaction) async {
        final invite = await transaction.get(inviteRef);
        final data = invite.data();
        final ownerUid = data?['ownerUid'] as String?;
        final expiresAt = data?['expiresAt'] as Timestamp?;
        if (ownerUid == null ||
            expiresAt == null ||
            expiresAt.toDate().isBefore(DateTime.now())) {
          throw StateError('This invite link has expired.');
        }
        if (ownerUid == _uid) throw StateError('This is your own invite link.');

        final friendshipRef = _social.doc(_pairId(ownerUid));
        final meRef = _firestore.collection('users').doc(_uid);
        final myBlockRef = meRef.collection('blocks').doc(ownerUid);
        final friendship = await transaction.get(friendshipRef);
        final me = await transaction.get(meRef);
        final myBlock = await transaction.get(myBlockRef);
        if (!me.exists) {
          throw StateError('Complete your TripRank profile first.');
        }
        if (myBlock.exists) {
          throw StateError('This invite is unavailable.');
        }
        if (friendship.data()?['status'] == 'accepted') return true;

        final existing = friendship.data();
        if (existing != null && existing['status'] == 'pending') {
          if (existing['toUid'] != _uid) {
            throw StateError('A friend request is already pending.');
          }
          transaction.update(friendshipRef, {
            'status': 'accepted',
            'toProfile': FriendProfile(
              uid: _uid,
              displayName: me.data()?['displayName'] as String? ?? 'Driver',
              avatarId: me.data()?['avatarId'] as String? ?? 'img1',
            ).toMap(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return true;
        }

        transaction.set(friendshipRef, {
          'fromUid': ownerUid,
          'toUid': _uid,
          'participants': [ownerUid, _uid],
          'fromProfile': Map<String, dynamic>.from(
            data?['ownerProfile'] as Map? ?? const {},
          ),
          'toProfile': FriendProfile(
            uid: _uid,
            displayName: me.data()?['displayName'] as String? ?? 'Driver',
            avatarId: me.data()?['avatarId'] as String? ?? 'img1',
          ).toMap(),
          'status': 'accepted',
          'source': 'invite_link',
          'inviteId': token,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return true;
      }),
      refreshPresence: refreshPresenceVisibility,
    );
  }

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to use Friends.');
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _social =>
      _firestore.collection('friendships');
  CollectionReference<Map<String, dynamic>> get _presence =>
      _firestore.collection('live_presence');
  DateTime? _lastPresenceWrite;
  Timer? _presenceTimer;
  _PendingPresence? _pendingPresence;
  Future<void> _presenceOperations = Future<void>.value();
  String _pairId(String otherUid) => ([_uid, otherUid]..sort()).join('_');

  // The friendship doc's embedded fromProfile/toProfile is a snapshot taken
  // once, at the moment the friendship was created or accepted — commonly
  // before the other person has even picked an avatar during onboarding.
  // It's never updated again, so refetch each friend's current public
  // profile here rather than trusting that frozen copy, falling back to it
  // only if the live read fails. users/{uid} is owner-read-only, so this
  // uses leaderboard/{uid} — the same publicly-readable profile mirror
  // search()/sendRequest() already read from — which is kept in sync with
  // avatarId/displayName by UserProfileService.
  Stream<List<FriendProfile>> watchFriends() => _social
      .where('participants', arrayContains: _uid)
      .snapshots()
      .asyncMap((snapshot) async {
        final snapshotProfiles = snapshot.docs
            .where((doc) => doc.data()['status'] == 'accepted')
            .map((doc) => _otherProfile(doc.data()))
            .toList(growable: false);
        final refreshed = await Future.wait(
          snapshotProfiles.map((profile) async {
            try {
              final live = await _firestore
                  .collection('leaderboard')
                  .doc(profile.uid)
                  .get();
              final data = live.data();
              if (data == null) return profile;
              return FriendProfile(
                uid: profile.uid,
                displayName:
                    data['displayName'] as String? ?? profile.displayName,
                avatarId: data['avatarId'] as String? ?? profile.avatarId,
                carMarkerId: data['carMarkerId'] as String?,
                requestId: profile.requestId,
              );
            } catch (_) {
              return profile;
            }
          }),
        );
        refreshed.sort(
          (a, b) => a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          ),
        );
        return refreshed;
      });

  Stream<List<FriendProfile>> watchIncomingRequests() => _social
      .where('participants', arrayContains: _uid)
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .where(
              (doc) =>
                  doc.data()['status'] == 'pending' &&
                  doc.data()['toUid'] == _uid,
            )
            .map((doc) {
              final profile = Map<String, dynamic>.from(
                doc.data()['fromProfile'] as Map? ?? const {},
              );
              return FriendProfile.fromMap({...profile, 'requestId': doc.id});
            })
            .toList(growable: false),
      );

  FriendProfile _otherProfile(Map<String, dynamic> data) {
    final key = data['fromUid'] == _uid ? 'toProfile' : 'fromProfile';
    return FriendProfile.fromMap(
      Map<String, dynamic>.from(data[key] as Map? ?? const {}),
    );
  }

  Future<List<FriendProfile>> search(String query) async {
    final name = query.trim();
    final key = name.toLowerCase();
    if (key.length < 4 || key.length > 20) return const [];
    final claim = await _firestore.collection('usernames').doc(key).get();
    if (!claim.exists) return const [];
    final data = claim.data()!;
    final owners = (data['legacyOwners'] as List?)
        ?.whereType<String>()
        .toList();
    final targetUid =
        data['userId'] as String? ??
        ((owners?.length == 1) ? owners!.first : null);
    if (targetUid == null || targetUid == _uid) return const [];
    if ((await _social.doc(_pairId(targetUid)).get()).exists) return const [];
    final board = await _firestore
        .collection('leaderboard')
        .doc(targetUid)
        .get();
    final profile = board.data();
    return [
      FriendProfile(
        uid: targetUid,
        displayName: profile?['displayName'] as String? ?? name,
        avatarId: profile?['avatarId'] as String? ?? 'img1',
      ),
    ];
  }

  /// Live "as you type" search — unlike [search] (exact username only, one
  /// result), this matches every username starting with [query] using
  /// Firestore's native prefix-range trick (the `usernames` doc id IS the
  /// lowercase username, so `startAt`/`endAt` with the Unicode max codepoint
  /// gives a true prefix scan with no extra index or search service).
  /// Already-connected/pending/self results are filtered out, same as
  /// [search], so only people you could actually add show up.
  Future<List<FriendProfile>> searchPrefix(String query) async {
    final prefix = query.trim().toLowerCase();
    // Usernames are 4-20 chars (see search() above) — anything longer is
    // never a real username (a pasted link, for instance) and isn't worth
    // sending to Firestore at all.
    if (prefix.length < 2 || prefix.length > 20) return const [];

    final snapshot = await _firestore
        .collection('usernames')
        .orderBy(FieldPath.documentId)
        .startAt([prefix])
        .endAt(['$prefix'])
        .limit(20)
        .get();

    final results = <FriendProfile>[];
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final owners = (data['legacyOwners'] as List?)
          ?.whereType<String>()
          .toList();
      final targetUid =
          data['userId'] as String? ??
          ((owners?.length == 1) ? owners!.first : null);
      if (targetUid == null || targetUid == _uid) continue;
      if ((await _social.doc(_pairId(targetUid)).get()).exists) continue;

      final board = await _firestore
          .collection('leaderboard')
          .doc(targetUid)
          .get();
      final profile = board.data();
      results.add(
        FriendProfile(
          uid: targetUid,
          displayName: profile?['displayName'] as String? ?? doc.id,
          avatarId: profile?['avatarId'] as String? ?? 'img1',
          username: doc.id,
        ),
      );
    }
    return results;
  }

  Future<FriendProfile> _myProfile() async {
    final data =
        (await _firestore.collection('users').doc(_uid).get()).data() ??
        const <String, dynamic>{};
    return FriendProfile(
      uid: _uid,
      displayName: data['displayName'] as String? ?? 'Driver',
      avatarId: data['avatarId'] as String? ?? 'img1',
    );
  }

  Future<void> sendRequest(String targetUid) async {
    final me = await _myProfile();
    final target =
        (await _firestore.collection('leaderboard').doc(targetUid).get())
            .data();
    await _social.doc(_pairId(targetUid)).set({
      'fromUid': _uid,
      'toUid': targetUid,
      'participants': [_uid, targetUid],
      'fromProfile': me.toMap(),
      'toProfile': {
        'uid': targetUid,
        'displayName': target?['displayName'] as String? ?? 'Driver',
        'avatarId': target?['avatarId'] as String? ?? 'img1',
      },
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> respond(String requestId, {required bool accept}) async {
    final ref = _social.doc(requestId);
    if (!accept) {
      await ref.delete();
      return;
    }
    final me = await _myProfile();
    await runFriendshipMutation<void>(
      mutation: () => ref.update({
        'status': 'accepted',
        'toProfile': me.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
      refreshPresence: refreshPresenceVisibility,
    );
  }

  Future<void> remove(String friendUid) async {
    await runFriendshipMutation<void>(
      mutation: () => _social.doc(_pairId(friendUid)).delete(),
      refreshPresence: refreshPresenceVisibility,
    );
  }

  Future<void> block(String targetUid) async {
    final batch = _firestore.batch();
    batch.set(
      _firestore
          .collection('users')
          .doc(_uid)
          .collection('blocks')
          .doc(targetUid),
      {'uid': targetUid, 'createdAt': FieldValue.serverTimestamp()},
    );
    batch.delete(_social.doc(_pairId(targetUid)));
    await runFriendshipMutation<void>(
      mutation: batch.commit,
      refreshPresence: refreshPresenceVisibility,
    );
  }

  /// Flags a user for abuse-team review. Write-only from the client — the
  /// report is never readable back by the reporter or the reported user,
  /// only by server-side tooling (Firestore console / a future admin tool).
  Future<void> report(
    String targetUid, {
    required String reason,
    String? details,
  }) async {
    await _firestore.collection('reports').add({
      'reporterUid': _uid,
      'targetUid': targetUid,
      'reason': reason,
      if (details != null && details.trim().isNotEmpty)
        'details': details.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<FriendPresence>> watchFriendPresence() {
    late StreamController<List<FriendPresence>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
    friendshipsSubscription;
    final presenceSubscriptions =
        <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};
    Timer? expiryTimer;
    final latest = <String, FriendPresence>{};

    void emitFresh() {
      if (controller.isClosed) return;
      controller.add(
        latest.values
            .where((presence) => presence.uid != _uid && presence.isFresh)
            .toList(growable: false),
      );
    }

    void subscribeToPresence(String friendUid) {
      if (presenceSubscriptions.containsKey(friendUid)) return;
      presenceSubscriptions[friendUid] = _presence
          .doc(friendUid)
          .snapshots()
          .listen(
            (snapshot) {
              final data = snapshot.data();
              if (data == null) {
                latest.remove(friendUid);
              } else {
                latest[friendUid] = FriendPresence.fromMap(data);
              }
              emitFresh();
            },
            onError: (Object error, StackTrace stackTrace) {
              latest.remove(friendUid);
              emitFresh();
              if (!controller.isClosed) {
                controller.addError(error, stackTrace);
              }
            },
          );
    }

    controller = StreamController<List<FriendPresence>>(
      onListen: () {
        friendshipsSubscription = _social
            .where('participants', arrayContains: _uid)
            .snapshots()
            .listen((snapshot) {
              final acceptedFriendUids = snapshot.docs
                  .where((doc) => doc.data()['status'] == 'accepted')
                  .map((doc) => _otherProfile(doc.data()).uid)
                  .where((uid) => uid.isNotEmpty)
                  .toSet();
              final removed = presenceSubscriptions.keys
                  .where((uid) => !acceptedFriendUids.contains(uid))
                  .toList(growable: false);
              for (final uid in removed) {
                presenceSubscriptions.remove(uid)?.cancel();
                latest.remove(uid);
              }
              for (final uid in acceptedFriendUids) {
                subscribeToPresence(uid);
              }
              emitFresh();
            }, onError: controller.addError);
        expiryTimer = Timer.periodic(
          const Duration(seconds: 5),
          (_) => emitFresh(),
        );
      },
      onCancel: () async {
        expiryTimer?.cancel();
        await friendshipsSubscription?.cancel();
        for (final subscription in presenceSubscriptions.values) {
          await subscription.cancel();
        }
        presenceSubscriptions.clear();
      },
    );
    return controller.stream;
  }

  // Raw GPS noise — a few meters even while standing still, worse indoors
  // or in dense areas — would otherwise make this person's marker visibly
  // jitter on every friend's map, since each noisy fix is an independent,
  // uncorrelated random walk. That's especially jarring when two people
  // are near/at the same spot and their independent noise fights for the
  // same screen space. Smoothing it here (an exponential moving average)
  // before it ever reaches Firestore fixes it once for every viewer,
  // instead of asking each client's map to compensate for the sender's
  // raw noise.
  static const double _presenceSmoothingAlpha = 0.35;
  double? _smoothedLat;
  double? _smoothedLng;

  Future<void> publishPresence({
    required double latitude,
    required double longitude,
    required double heading,
    required double speedKmh,
  }) async {
    final smoothedLat = _smoothedLat == null
        ? latitude
        : _smoothedLat! + _presenceSmoothingAlpha * (latitude - _smoothedLat!);
    final smoothedLng = _smoothedLng == null
        ? longitude
        : _smoothedLng! + _presenceSmoothingAlpha * (longitude - _smoothedLng!);
    _smoothedLat = smoothedLat;
    _smoothedLng = smoothedLng;

    _pendingPresence = _PendingPresence(
      latitude: smoothedLat,
      longitude: smoothedLng,
      heading: heading,
      speedKmh: speedKmh,
    );
    _schedulePresenceWrite();
  }

  void _schedulePresenceWrite() {
    final now = DateTime.now();
    final elapsed = _lastPresenceWrite == null
        ? const Duration(seconds: 5)
        : now.difference(_lastPresenceWrite!);
    if (elapsed < const Duration(seconds: 5)) {
      _presenceTimer ??= Timer(const Duration(seconds: 5) - elapsed, () {
        _presenceTimer = null;
        if (_pendingPresence != null) _schedulePresenceWrite();
      });
      return;
    }
    _presenceTimer?.cancel();
    _presenceTimer = null;
    final pending = _pendingPresence!;
    _pendingPresence = null;
    _lastPresenceWrite = now;
    _enqueuePresenceOperation(() async {
      final visibleTo = await _acceptedFriendUids();
      await _presence.doc(_uid).set({
        'uid': _uid,
        'latitude': pending.latitude,
        'longitude': pending.longitude,
        'heading': pending.heading,
        'speedKmh': pending.speedKmh,
        'visibleTo': visibleTo,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<List<String>> _acceptedFriendUids() async {
    final friendships = await _social
        .where('participants', arrayContains: _uid)
        .get();
    return friendships.docs
        .where((doc) => doc.data()['status'] == 'accepted')
        .map((doc) {
          final data = doc.data();
          return data['fromUid'] == _uid
              ? data['toUid'] as String?
              : data['fromUid'] as String?;
        })
        .whereType<String>()
        .toSet()
        .toList(growable: false);
  }

  /// Recomputes the query hint on the current presence document after a
  /// friendship or block mutation. Authorization is still independently
  /// checked by Firestore rules on every read.
  Future<void> refreshPresenceVisibility() {
    return _enqueuePresenceOperation(() async {
      final visibleTo = await _acceptedFriendUids();
      try {
        await _presence.doc(_uid).update({
          'visibleTo': visibleTo,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } on FirebaseException catch (error) {
        // Parked users normally have no presence document.
        if (error.code != 'not-found') rethrow;
      }
    });
  }

  Future<void> clearPresence() async {
    _presenceTimer?.cancel();
    _presenceTimer = null;
    _pendingPresence = null;
    _lastPresenceWrite = null;
    _smoothedLat = null;
    _smoothedLng = null;
    // Nothing to clear if no one was ever signed in — this runs before every
    // sign-in/sign-out (see beforeAccountChange), including a brand-new
    // user's very first "Continue with Google" tap, when there is no prior
    // session yet. That's a legitimate no-op, not an error.
    if (_auth.currentUser == null) return;
    await _enqueuePresenceOperation(() => _presence.doc(_uid).delete());
  }

  Future<void> _enqueuePresenceOperation(Future<void> Function() operation) {
    final result = _presenceOperations.then((_) => operation());
    _presenceOperations = result.catchError((_) {});
    return result;
  }
}

final friendServiceProvider = Provider<FriendService>((ref) => FriendService());
final friendsProvider = StreamProvider<List<FriendProfile>>(
  (ref) => ref.watch(friendServiceProvider).watchFriends(),
);
final incomingFriendRequestsProvider = StreamProvider<List<FriendProfile>>(
  (ref) => ref.watch(friendServiceProvider).watchIncomingRequests(),
);
final friendPresenceProvider = StreamProvider<List<FriendPresence>>(
  (ref) => ref.watch(friendServiceProvider).watchFriendPresence(),
);
