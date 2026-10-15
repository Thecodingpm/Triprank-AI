import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/driver_battle.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

final driverBattleRepositoryProvider = Provider<DriverBattleRepository>(
  (ref) => DriverBattleRepository(),
);

class DriverBattleRepository {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final TrustedBackend _backend;
  DriverBattleRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    TrustedBackend? backend,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _backend = backend ?? TrustedBackend();
  String? get currentUid => _auth.currentUser?.uid;
  Future<DriverBattle> createBattle({
    required BattleParticipant creator,
  }) async {
    final result = await _backend.call('driverBattle', {'action': 'create'});
    return DriverBattle.fromMap(result, result['id'] as String);
  }

  Future<DriverBattle> joinBattleByCode({
    required String code,
    required BattleParticipant opponent,
  }) async {
    final result = await _backend.call('driverBattle', {
      'action': 'join',
      'code': code,
    });
    return DriverBattle.fromMap(result, result['id'] as String);
  }

  Stream<List<DriverBattle>> streamUserBattles(String uid) => _firestore
      .collection('driver_battles')
      .where('participants', arrayContains: uid)
      .orderBy('createdAt', descending: true)
      .limit(30)
      .snapshots()
      .map(
        (s) => s.docs.map((d) => DriverBattle.fromMap(d.data(), d.id)).toList(),
      );
  Future<DriverBattle?> getBattleById(String id) async {
    final doc = await _firestore.collection('driver_battles').doc(id).get();
    return doc.exists ? DriverBattle.fromMap(doc.data()!, id) : null;
  }
}
