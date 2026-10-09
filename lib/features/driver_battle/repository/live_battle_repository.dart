import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/live_battle_session.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

final liveBattleRepositoryProvider = Provider<LiveBattleRepository>(
  (ref) => LiveBattleRepository(),
);

class LiveBattleRepository {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final TrustedBackend _backend;
  LiveBattleRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    TrustedBackend? backend,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _backend = backend ?? TrustedBackend();
  String? get currentUid => _auth.currentUser?.uid;
  Future<LiveBattleSession> _call(
    String action,
    Map<String, dynamic> data,
  ) async {
    final result = await _backend.call('liveBattle', {
      'action': action,
      ...data,
    });
    return LiveBattleSession.fromMap(result, result['id'] as String);
  }

  Future<LiveBattleSession> createLiveBattle({
    required LiveDriverState host,
    required double targetDistanceMeters,
    bool isPrivate = false,
  }) => _call('create', {
    'targetDistanceMeters': targetDistanceMeters,
    'isPrivate': isPrivate,
  });
  Future<LiveBattleSession> joinLiveBattle({
    required String code,
    required LiveDriverState opponent,
  }) => _call('join', {'code': code});
  Future<LiveBattleSession> joinBotToBattle({required String battleId}) =>
      _call('bot', {'battleId': battleId});
  Stream<LiveBattleSession?> streamLiveBattle(String id) => _firestore
      .collection('live_battles')
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? LiveBattleSession.fromMap(d.data()!, d.id) : null);
  Future<void> toggleReady({
    required String battleId,
    required bool isHost,
    required bool isReady,
  }) async {
    await _call('ready', {'battleId': battleId, 'isReady': isReady});
  }

  Future<void> pushTelemetry({
    required String battleId,
    required bool isHost,
    required double speed,
    required double distance,
    required double score,
    double? lat,
    double? lng,
  }) async {
    // The server determines the caller's side from the verified UID.
    await _call('telemetry', {
      'battleId': battleId,
      'speed': speed,
      'distance': distance,
      'score': score,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    });
  }

  Future<void> finishBattle({
    required String battleId,
    required bool isHost,
    required int finishTimeMs,
  }) async {
    await _call('finish', {'battleId': battleId});
  }

  Future<void> forfeitBattle({
    required String battleId,
    required bool isHost,
  }) async {
    await _call('forfeit', {'battleId': battleId});
  }

  Future<void> rematchBattle(String id) async {
    await _call('rematch', {'battleId': id});
  }

  Future<void> cancelBattle(String id) async {
    await _call('cancel', {'battleId': id});
  }
}
