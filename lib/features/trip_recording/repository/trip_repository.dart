import 'dart:convert';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_sync_service.dart';
import 'package:trip_pulse_ai/features/trips/data/route_codec.dart';

class TripRepository {
  static final Map<String, Future<Database>> _databases = {};
  final String? userId;
  Future<void>? _restoration;
  Future<void>? _retry;
  final CloudTripSyncService? _customCloudSyncService;

  TripRepository({CloudTripSyncService? cloudSyncService, String? userId})
    : userId = userId ?? _authenticatedUid(),
      _customCloudSyncService = cloudSyncService;

  TripRepository.forUser(this.userId, {CloudTripSyncService? cloudSyncService})
    : _customCloudSyncService = cloudSyncService;

  static String? _authenticatedUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static String databaseNameFor(String? uid) => uid == null
      ? 'triprank_signed_out.db'
      : 'triprank_${base64Url.encode(utf8.encode(uid)).replaceAll('=', '')}.db';

  CloudTripSyncService get cloudSyncService =>
      _customCloudSyncService?.scopedTo(userId) ??
      CloudTripSyncService(
        currentUserIdProvider: () =>
            _authenticatedUid() == userId ? userId : null,
      );

  Future<Database> get database async {
    final key = databaseNameFor(userId);
    return _databases.putIfAbsent(key, _initDatabase);
  }

  /// Closes and permanently removes the database scoped to this account.
  Future<void> deleteLocalAccountData() async {
    final key = databaseNameFor(userId);
    final existing = _databases.remove(key);
    if (existing != null) {
      final db = await existing;
      await db.close();
    }

    final path = join(await getDatabasesPath(), key);
    if (await databaseExists(path)) {
      await deleteDatabase(path);
    }
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    // The unowned legacy trippulse.db is preserved, never assigned to a new account.
    final path = join(dbPath, databaseNameFor(userId));

    return openDatabase(
      path,
      version: 7, // v7: performance indices on trips table
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE trips(
            id TEXT PRIMARY KEY,
            name TEXT,
            startTime INTEGER NOT NULL,
            endTime INTEGER,
            status INTEGER NOT NULL,
            route TEXT,
            events TEXT,
            analytics TEXT,
            startAddress TEXT,
            endAddress TEXT,
            notes TEXT,
            category TEXT DEFAULT 'personal',
            purpose TEXT,
            routeCompressionVersion INTEGER DEFAULT 1,
            vehicleId TEXT,
            syncStatus TEXT DEFAULT 'LOCAL_SAVED',
            schemaVersion INTEGER DEFAULT 1,
            startSource TEXT DEFAULT 'manual',
            driveTogetherSessionId TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE user_stats(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            totalTrips INTEGER DEFAULT 0,
            totalDistanceKm REAL DEFAULT 0,
            totalDurationMs INTEGER DEFAULT 0,
            averageScore REAL DEFAULT 0,
            xp INTEGER DEFAULT 0,
            level INTEGER DEFAULT 1,
            streak INTEGER DEFAULT 0,
            lastTripDate TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE achievements(
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT,
            iconName TEXT,
            unlockedAt TEXT,
            isUnlocked INTEGER DEFAULT 0,
            progress REAL DEFAULT 0,
            targetValue REAL DEFAULT 1
          )
        ''');

        await db.execute('''
          CREATE TABLE sync_queue(
            id TEXT PRIMARY KEY,
            tripId TEXT NOT NULL,
            operation TEXT NOT NULL,
            attempts INTEGER DEFAULT 0,
            lastAttempt INTEGER,
            createdAt INTEGER NOT NULL,
            payloadRef TEXT
          )
        ''');

        // Insert default user stats row
        await db.insert('user_stats', {
          'totalTrips': 0,
          'totalDistanceKm': 0.0,
          'totalDurationMs': 0,
          'averageScore': 0.0,
          'xp': 0,
          'level': 1,
          'streak': 0,
        });

        // Performance indices — trips table is queried by status and startTime
        // on every screen load; without indices these are full-table scans.
        await db.execute('CREATE INDEX idx_trips_status ON trips(status)');
        await db.execute(
          'CREATE INDEX idx_trips_starttime ON trips(startTime)',
        );
        await db.execute(
          'CREATE INDEX idx_trips_status_starttime ON trips(status, startTime)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Run migrations incrementally — each version block adds what's new.
        // Always add new blocks below when bumping `version` above.
        if (oldVersion < 2) {
          // v2: added optional notes column to trips
          await db.execute('ALTER TABLE trips ADD COLUMN notes TEXT');
        }
        if (oldVersion < 3) {
          // v3: added category and purpose for business tax mileage logging
          await db.execute(
            "ALTER TABLE trips ADD COLUMN category TEXT DEFAULT 'personal'",
          );
          await db.execute('ALTER TABLE trips ADD COLUMN purpose TEXT');
        }
        if (oldVersion < 4) {
          // v4: added routeCompressionVersion, vehicleId, syncStatus, schemaVersion
          await db.execute(
            'ALTER TABLE trips ADD COLUMN routeCompressionVersion INTEGER DEFAULT 1',
          );
          await db.execute('ALTER TABLE trips ADD COLUMN vehicleId TEXT');
          await db.execute(
            "ALTER TABLE trips ADD COLUMN syncStatus TEXT DEFAULT 'LOCAL_SAVED'",
          );
          await db.execute(
            'ALTER TABLE trips ADD COLUMN schemaVersion INTEGER DEFAULT 1',
          );

          // Future sync queue infrastructure (Step 14)
          await db.execute('''
            CREATE TABLE IF NOT EXISTS sync_queue(
              id TEXT PRIMARY KEY,
              tripId TEXT NOT NULL,
              operation TEXT NOT NULL,
              attempts INTEGER DEFAULT 0,
              lastAttempt INTEGER,
              createdAt INTEGER NOT NULL,
              payloadRef TEXT
            )
          ''');
        }
        if (oldVersion < 5) {
          // v5: added startSource to tag auto-detected vs manual trips
          await db.execute(
            "ALTER TABLE trips ADD COLUMN startSource TEXT DEFAULT 'manual'",
          );
        }
        if (oldVersion < 6) {
          await db.execute(
            'ALTER TABLE trips ADD COLUMN driveTogetherSessionId TEXT',
          );
        }
        if (oldVersion < 7) {
          // v7: performance indices — avoids full-table scans on status/startTime
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_trips_status ON trips(status)',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_trips_starttime ON trips(startTime)',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_trips_status_starttime ON trips(status, startTime)',
          );
        }
      },
    );
  }

  Future<void> insertTrip(Trip trip) async {
    final db = await database;
    // Step 9: Newly completed trips use V2 compressed codec
    Trip tripToSave = trip;
    if (tripToSave.routeCompressionVersion != 2) {
      tripToSave = tripToSave.copyWith(
        routeCompressionVersion: 2,
        schemaVersion: 2,
      );
    }

    try {
      await db.insert(
        'trips',
        tripToSave.toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (primaryError) {
      // V2 compression failed — try V1 legacy JSON before giving up.
      debugPrint(
        '[TripRepository] V2 insert failed ($primaryError); trying V1 fallback',
      );
      try {
        tripToSave = trip.copyWith(
          routeCompressionVersion: 1,
          schemaVersion: 1,
        );
        await db.insert(
          'trips',
          tripToSave.toLocalMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (fallbackError) {
        // Both attempts failed — rethrow so stopTrip() can reset state to idle
        // instead of leaving the app stuck in RecordingState.saving.
        debugPrint('[TripRepository] V1 fallback also failed: $fallbackError');
        rethrow;
      }
    }
    _syncTripToCloud(tripToSave);
  }

  Future<void> updateTrip(Trip trip) async {
    final db = await database;
    await db.update(
      'trips',
      trip.toLocalMap(),
      where: 'id = ?',
      whereArgs: [trip.id],
    );
    _syncTripToCloud(trip);
  }

  Future<void> deleteTrip(String tripId) async {
    final db = await database;
    await db.delete('trips', where: 'id = ?', whereArgs: [tripId]);
    _deleteTripFromCloud(tripId);
  }

  Future<void> _syncTripToCloud(Trip trip) async {
    try {
      final res = await cloudSyncService.uploadTrip(trip: trip);
      final db = await database;
      // A quota-exceeded Storage error won't clear itself on retry — keep
      // retrying it forever and every app launch repeats the same failed
      // upload for every unsynced trip. Mark it as permanently blocked so
      // _retryPendingUploads stops picking it back up.
      final status = res.isSuccess
          ? 'SYNCED'
          : (res.errorMessage?.contains('quota-exceeded') == true
                ? 'SYNC_BLOCKED'
                : 'FAILED');
      await db.update(
        'trips',
        {'syncStatus': status},
        where: 'id = ?',
        whereArgs: [trip.id],
      );
    } catch (_) {}
  }

  Future<void> _deleteTripFromCloud(String tripId) async {
    try {
      await cloudSyncService.deleteTripFromCloud(tripId);
    } catch (_) {}
  }

  /// Copy only after the user explicitly identifies the legacy device data
  /// as theirs. Never delete or attach the unowned database automatically.
  Future<int> recoverLegacyTrips() async {
    if (userId == null) throw StateError('Sign in before recovering trips.');
    final path = join(await getDatabasesPath(), 'trippulse.db');
    if (!await databaseExists(path)) return 0;
    final legacy = await openDatabase(
      path,
      readOnly: true,
      singleInstance: false,
    );
    try {
      final rows = await legacy.query('trips');
      final db = await database;
      final columns = (await db.rawQuery(
        'PRAGMA table_info(trips)',
      )).map((row) => row['name'] as String).toSet();
      var copied = 0;
      await db.transaction((tx) async {
        for (final row in rows) {
          final existing = await tx.query(
            'trips',
            columns: ['id'],
            where: 'id = ?',
            whereArgs: [row['id']],
            limit: 1,
          );
          if (existing.isNotEmpty) continue;
          final data = Map<String, Object?>.from(row)
            ..removeWhere((key, _) => !columns.contains(key))
            ..['syncStatus'] = 'LOCAL_SAVED';
          await tx.insert('trips', data);
          copied++;
        }
      });
      return copied;
    } finally {
      await legacy.close();
    }
  }

  Future<int> legacyTripCount() async {
    final path = join(await getDatabasesPath(), 'trippulse.db');
    if (!await databaseExists(path)) return 0;
    final legacy = await openDatabase(
      path,
      readOnly: true,
      singleInstance: false,
    );
    try {
      return Sqflite.firstIntValue(
            await legacy.rawQuery('SELECT COUNT(*) FROM trips'),
          ) ??
          0;
    } finally {
      await legacy.close();
    }
  }

  Future<void> retryPendingUploads() =>
      _retry ??= _retryPendingUploads().whenComplete(() => _retry = null);

  Future<void> _retryPendingUploads() async {
    if (userId == null) return;
    final db = await database;
    final rows = await db.query(
      'trips',
      where:
          "syncStatus IS NULL OR syncStatus NOT IN ('SYNCED', 'SYNC_BLOCKED')",
    );
    for (final row in rows) {
      if (cloudSyncService.currentUserId != userId) break;
      await _syncTripToCloud(Trip.fromMap(row));
    }
  }

  Future<void> restoreTripsFromCloud() => _restoration ??=
      _restoreTripsFromCloud().whenComplete(() => _restoration = null);

  Future<void> _restoreTripsFromCloud() async {
    final metadataList = await cloudSyncService.fetchTripMetadataList();
    if (metadataList.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final dto in metadataList) {
      batch.insert(
        'trips',
        dto.toDomainTrip().copyWith(syncStatus: 'SYNCED').toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Trip?> getTripById(String id) async {
    final db = await database;
    final maps = await db.query('trips', where: 'id = ?', whereArgs: [id]);

    Trip? trip;
    if (maps.isNotEmpty) {
      trip = Trip.fromMap(maps.first, includeRoute: true);
    } else {
      final cloudDto = await cloudSyncService.fetchTripMetadata(id);
      if (cloudDto != null) {
        trip = cloudDto.toDomainTrip();
      }
    }

    if (trip == null) return null;

    // LOCAL-FIRST: If route is already populated, return immediately
    if (trip.route.isNotEmpty) {
      return trip;
    }

    // Lazy load route from cloud on-demand if empty locally
    try {
      final cloudDto = await cloudSyncService.fetchTripMetadata(id);
      if (cloudDto != null) {
        List<GpsPoint> route = const [];
        if (cloudDto.routeStoragePath != null) {
          route = await cloudSyncService.downloadRoute(
            cloudDto.routeStoragePath!,
          );
        } else if (cloudDto.legacyRoutePayload != null) {
          route = RouteCodecRegistry.decode(cloudDto.legacyRoutePayload!);
        }

        if (route.isNotEmpty) {
          final encoded = RouteCodecRegistry.encode(route, version: 2);
          await db.update(
            'trips',
            {'route': encoded, 'routeCompressionVersion': 2},
            where: 'id = ?',
            whereArgs: [id],
          );
          return trip.copyWith(route: route);
        }
      }
    } catch (e) {
      debugPrint('getTripById lazy route download notice: $e');
    }

    return trip;
  }

  Future<List<Trip>> getAllTrips({
    int? limit,
    int? offset,
    bool includeRoute = true,
  }) async {
    final db = await database;
    final maps = await db.query(
      'trips',
      where: 'status = ?',
      whereArgs: [TripStatus.completed.index],
      orderBy: 'startTime DESC',
      limit: limit,
      offset: offset,
    );
    final trips = <Trip>[];
    for (final m in maps) {
      try {
        trips.add(Trip.fromMap(m, includeRoute: includeRoute));
      } catch (e) {
        // Skip malformed local trips
      }
    }
    return trips;
  }

  /// Lightweight summary query that skips decoding route coordinates (Step 11).
  Future<List<Trip>> getAllTripSummaries({int? limit, int? offset}) async {
    return getAllTrips(limit: limit, offset: offset, includeRoute: false);
  }

  Future<List<Trip>> getTripsBetween(
    DateTime start,
    DateTime end, {
    bool includeRoute = true,
  }) async {
    final db = await database;
    final maps = await db.query(
      'trips',
      where: 'startTime >= ? AND startTime <= ? AND status = ?',
      whereArgs: [
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        TripStatus.completed.index,
      ],
      orderBy: 'startTime DESC',
    );
    final trips = <Trip>[];
    for (final m in maps) {
      try {
        trips.add(Trip.fromMap(m, includeRoute: includeRoute));
      } catch (e) {
        // Skip malformed local trips
      }
    }
    return trips;
  }

  Future<int> getTripCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM trips WHERE status = ?',
      [TripStatus.completed.index],
    );
    return result.first['count'] as int;
  }

  // User Stats
  Future<Map<String, dynamic>> getUserStats() async {
    final db = await database;
    final results = await db.query('user_stats', limit: 1);
    return results.isNotEmpty ? results.first : {};
  }

  Future<void> updateUserStats(Map<String, dynamic> stats) async {
    final db = await database;
    await db.update('user_stats', stats, where: 'id = 1');
  }

  // Achievements
  Future<List<Map<String, dynamic>>> getAchievements() async {
    final db = await database;
    return db.query('achievements', orderBy: 'isUnlocked DESC, name ASC');
  }

  Future<void> upsertAchievement(Map<String, dynamic> achievement) async {
    final db = await database;
    await db.insert(
      'achievements',
      achievement,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Business / Tax Mileage
  Future<void> updateTripCategory(
    String tripId,
    String category, [
    String? purpose,
  ]) async {
    final db = await database;
    await db.update(
      'trips',
      {'category': category, 'purpose': purpose},
      where: 'id = ?',
      whereArgs: [tripId],
    );
    final trip = await getTripById(tripId);
    if (trip != null) {
      _syncTripToCloud(trip);
    }
  }

  Future<List<Trip>> getBusinessTrips({
    int? year,
    bool includeRoute = true,
  }) async {
    final db = await database;
    String whereClause = "category = 'business' AND status = ?";
    List<dynamic> whereArgs = [TripStatus.completed.index];
    if (year != null) {
      final startOfYear = DateTime(year, 1, 1).millisecondsSinceEpoch;
      final endOfYear = DateTime(
        year,
        12,
        31,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch;
      whereClause += " AND startTime >= ? AND startTime <= ?";
      whereArgs.addAll([startOfYear, endOfYear]);
    }
    final maps = await db.query(
      'trips',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'startTime DESC',
    );
    final trips = <Trip>[];
    for (final m in maps) {
      try {
        trips.add(Trip.fromMap(m, includeRoute: includeRoute));
      } catch (_) {}
    }
    return trips;
  }
}
