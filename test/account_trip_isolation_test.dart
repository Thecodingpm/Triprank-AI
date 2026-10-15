import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_sync_service.dart';
import 'cloud_trip_storage_test.dart' show InMemoryCloudTripStorageAdapter;

class DelayedTripRepository extends TripRepository {
  final Completer<List<Trip>> pending = Completer<List<Trip>>();
  DelayedTripRepository(String super.uid) : super.forUser();
  @override
  Future<List<Trip>> getAllTrips({
    int? limit,
    int? offset,
    bool includeRoute = true,
  }) => pending.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('triprank-accounts-');
    await databaseFactory.setDatabasesPath(directory.path);
  });
  tearDownAll(() async {
    await directory.delete(recursive: true);
  });

  test(
    'account switch clears cached history and rejects a delayed old account response',
    () async {
      final alice = DelayedTripRepository('delayed-alice');
      final bob = DelayedTripRepository('delayed-bob');
      final owner = StateProvider<TripRepository>((ref) => alice);
      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWith((ref) => ref.watch(owner)),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(tripHistoryProvider, (_, _) {});
      addTearDown(subscription.close);
      final oldNotifier = container.read(tripHistoryProvider.notifier);
      container.read(owner.notifier).state = bob;
      expect(container.read(tripHistoryProvider).trips, isEmpty);
      expect(oldNotifier.mounted, isFalse);
      bob.pending.complete([
        Trip(
          id: 'bob-trip',
          startTime: DateTime(2026),
          status: TripStatus.completed,
          route: const [],
          events: const [],
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      alice.pending.complete([
        Trip(
          id: 'alice-private',
          startTime: DateTime(2026),
          status: TripStatus.completed,
          route: const [],
          events: const [],
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(tripHistoryProvider).trips.single.id, 'bob-trip');
    },
  );

  test(
    'accounts isolate actual trip, stats, and achievement rows; switching back preserves them',
    () async {
      final alice = TripRepository(userId: 'alice'),
          bob = TripRepository(userId: 'bob');
      final trip = Trip(
        id: 'same-id',
        startTime: DateTime(2026),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );
      await alice.insertTrip(trip);
      await alice.updateUserStats({'xp': 250});
      await alice.upsertAchievement({
        'id': 'first',
        'name': 'First Drive',
        'isUnlocked': 1,
      });
      expect(await bob.getAllTrips(), isEmpty);
      expect((await bob.getUserStats())['xp'], 0);
      expect(await bob.getAchievements(), isEmpty);
      await bob.insertTrip(trip.copyWith(name: 'Bob trip'));
      await bob.deleteTrip('same-id');
      expect(await alice.getTripCount(), 1);
      expect((await TripRepository(userId: 'alice').getUserStats())['xp'], 250);
      expect((await alice.getAchievements()).length, 1);
    },
  );

  test(
    'signed-out storage never exposes either account or legacy unowned database',
    () async {
      final guest = TripRepository();
      expect(await guest.getAllTrips(), isEmpty);
      expect(TripRepository.databaseNameFor('alice'), isNot('trippulse.db'));
      expect(
        TripRepository.databaseNameFor('alice'),
        isNot(TripRepository.databaseNameFor('bob')),
      );
    },
  );

  test(
    'cloud restore uses real local schema and is idempotent for the owner',
    () async {
      final adapter = InMemoryCloudTripStorageAdapter();
      final sync = CloudTripSyncService(
        adapter: adapter,
        currentUserIdProvider: () => 'cloud-alice',
      );
      final trip = Trip(
        id: 'cloud-trip',
        name: 'Cloud Drive',
        startTime: DateTime(2026),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );
      await sync.uploadTrip(trip: trip);
      final repo = TripRepository(
        userId: 'cloud-alice',
        cloudSyncService: sync,
      );
      await repo.restoreTripsFromCloud();
      await repo.restoreTripsFromCloud();
      expect(await repo.getTripCount(), 1);
      expect((await repo.getTripById('cloud-trip'))?.name, 'Cloud Drive');
      expect(
        await TripRepository(
          userId: 'cloud-bob',
          cloudSyncService: sync,
        ).getAllTrips(),
        isEmpty,
      );
    },
  );

  test(
    'old repository cannot upload a trip using the new account identity',
    () async {
      String uid = 'switch-alice';
      final adapter = InMemoryCloudTripStorageAdapter();
      final sync = CloudTripSyncService(
        adapter: adapter,
        currentUserIdProvider: () => uid,
      );
      final repo = TripRepository(userId: uid, cloudSyncService: sync);
      uid = 'switch-bob';
      final result = await repo.cloudSyncService.uploadTrip(
        trip: Trip(
          id: 'late-trip',
          startTime: DateTime(2026),
          status: TripStatus.completed,
          route: const [],
          events: const [],
        ),
      );
      expect(result.status, CloudSyncResultStatus.unauthenticated);
      expect(adapter.firestoreDocs, isEmpty);
      expect(adapter.storageFiles, isEmpty);
    },
  );
  test(
    'failed cloud upload is retried without losing or duplicating local trips',
    () async {
      final adapter = InMemoryCloudTripStorageAdapter()..failRouteUpload = true;
      final sync = CloudTripSyncService(
        adapter: adapter,
        currentUserIdProvider: () => 'retry-owner',
      );
      final repo = TripRepository(
        userId: 'retry-owner',
        cloudSyncService: sync,
      );
      await repo.insertTrip(
        Trip(
          id: 'retry-trip',
          startTime: DateTime(2026),
          status: TripStatus.completed,
          route: const [],
          events: const [],
        ),
      );
      await repo.retryPendingUploads();
      expect(await repo.getTripCount(), 1);
      expect(adapter.firestoreDocs, isEmpty);
      adapter.failRouteUpload = false;
      await repo.retryPendingUploads();
      await repo.retryPendingUploads();
      expect(adapter.firestoreDocs.length, 1);
      expect(await repo.getTripCount(), 1);
      final rows = await (await repo.database).query('trips');
      expect(rows.single['syncStatus'], 'SYNCED');
    },
  );

  test(
    'legacy recovery copies only on explicit request, preserves original and is idempotent',
    () async {
      final legacy = await databaseFactory.openDatabase(
        '${directory.path}/trippulse.db',
      );
      await legacy.execute(
        'CREATE TABLE trips(id TEXT PRIMARY KEY, startTime INTEGER, status INTEGER, route TEXT, events TEXT)',
      );
      await legacy.insert('trips', {
        'id': 'old-trip',
        'startTime': DateTime(2026).millisecondsSinceEpoch,
        'status': TripStatus.completed.index,
        'route': '[]',
        'events': '[]',
      });
      await legacy.close();
      final repo = TripRepository.forUser('legacy-owner');
      expect(await repo.getTripCount(), 0);
      expect(await repo.legacyTripCount(), 1);
      expect(await repo.recoverLegacyTrips(), 1);
      expect(await repo.recoverLegacyTrips(), 0);
      expect(await repo.getTripCount(), 1);
      expect(await repo.legacyTripCount(), 1);
      expect(await TripRepository.forUser('other-owner').getTripCount(), 0);
      await expectLater(
        TripRepository.forUser(null).recoverLegacyTrips(),
        throwsStateError,
      );
    },
  );
  test(
    'old Android cloud records restore numeric status and embedded route',
    () async {
      final adapter = InMemoryCloudTripStorageAdapter();
      final old = {
        'id': 'old-android-cloud',
        'startTime': DateTime(2026).millisecondsSinceEpoch,
        'status': 2,
        'route': jsonEncode([
          {
            'latitude': 37.7,
            'longitude': -122.4,
            'timestamp': DateTime(2026).millisecondsSinceEpoch,
            'speed': 0.0,
            'altitude': 0.0,
            'heading': 0.0,
            'accuracy': 5.0,
          },
        ]),
        'events': '[]',
        'analytics': null,
      };
      adapter.firestoreDocs['compat-owner/old-android-cloud'] = old;
      final repo = TripRepository(
        userId: 'compat-owner',
        cloudSyncService: CloudTripSyncService(
          adapter: adapter,
          currentUserIdProvider: () => 'compat-owner',
        ),
      );
      await repo.restoreTripsFromCloud();
      expect(await repo.getTripCount(), 1);
      final trip = await repo.getTripById('old-android-cloud');
      expect(trip?.status, TripStatus.completed);
      expect(trip?.route.length, 1);
      expect(trip?.route.single.latitude, 37.7);
    },
  );
}
