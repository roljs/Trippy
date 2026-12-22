import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';
import 'package:trippy/services/offline/offline_sync_service.dart';

class _FakeAttachmentCacheService implements AttachmentCacheService {
  final Map<String, Uint8List> _store = {};

  @override
  Future<bool> isCached(String rawUrlOrPath) async =>
      _store.containsKey(rawUrlOrPath.trim());

  @override
  Future<Uint8List?> getCachedBytes(String rawUrlOrPath) async =>
      _store[rawUrlOrPath.trim()];

  @override
  Future<String?> getCachedFilePath(String rawUrlOrPath) async => null;

  @override
  Future<void> cacheBytesDirectly(
    String rawUrlOrPath,
    Uint8List bytes, {
    String? fileName,
  }) async {
    _store[rawUrlOrPath.trim()] = bytes;
  }

  @override
  Future<Uint8List?> downloadAndCache(
    String rawUrlOrPath, {
    String? fileName,
  }) async {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    _store[rawUrlOrPath.trim()] = bytes;
    return bytes;
  }

  @override
  Future<void> removeCached(String rawUrlOrPath) async {
    _store.remove(rawUrlOrPath.trim());
  }

  @override
  Future<void> clearAll() async => _store.clear();

  @override
  Future<int> getCacheSizeBytes() async =>
      _store.values.fold<int>(0, (sum, b) => sum + b.length);
}

void main() {
  group('OfflineSyncService Tests', () {
    late MockTripRepository repo;
    late OfflineSyncService syncService;

    setUp(() {
      repo = MockTripRepository();
      syncService = OfflineSyncService(
        repo: repo,
        attachmentCache: AttachmentCacheService(),
      );
    });

    test('checkTripStatus returns initial status correctly', () async {
      final status = await syncService.checkTripStatus('trip_japan_2026');

      expect(status.tripId, equals('trip_japan_2026'));
      expect(status.isDownloaded, isTrue);
      expect(status.staysCount, greaterThan(0));
      expect(status.flightsCount, greaterThan(0));
      expect(status.activitiesCount, greaterThan(0));
    });

    test('prefetchTripForOffline executes progress callbacks and marks downloaded', () async {
      // The only file of this trip that comes from the network
      final trip = await repo.getTripById('trip_japan_2026');
      await AttachmentCacheService()
          .cacheBytesDirectly(trip!.coverImageUrl!, Uint8List.fromList([1]));
      final progressSteps = <String>[];
      final progressValues = <double>[];

      final status = await syncService.prefetchTripForOffline(
        'trip_japan_2026',
        onProgress: (msg, pct) {
          progressSteps.add(msg);
          progressValues.add(pct);
        },
      );

      expect(status.isDownloaded, isTrue);
      expect(status.lastSyncedAt, isNotNull);
      expect(progressSteps, isNotEmpty);
      expect(progressValues.last, equals(1.0));
      expect(progressSteps.last, contains('Trip ready for offline use'));
    });

    test('removeTripOfflineCache clears offline status for trip', () async {
      await syncService.prefetchTripForOffline('trip_japan_2026');
      await syncService.removeTripOfflineCache('trip_japan_2026');

      final status = await syncService.checkTripStatus('trip_japan_2026');
      expect(status.tripId, equals('trip_japan_2026'));
    });

    test('TripOfflineStatus data class properties and copyWith', () {
      const initial = TripOfflineStatus(
        tripId: 'test_123',
        isDownloaded: false,
        staysCount: 3,
        flightsCount: 2,
        activitiesCount: 10,
        totalAttachments: 4,
        cachedAttachments: 2,
      );

      expect(initial.totalItems, equals(16)); // 1 trip + 3 + 2 + 10
      expect(initial.hasMissingAttachments, isTrue);

      final updated = initial.copyWith(
        isDownloaded: true,
        cachedAttachments: 4,
      );

      expect(updated.isDownloaded, isTrue);
      expect(updated.hasMissingAttachments, isFalse);
    });

    test('prefetchTripForOffline caches opted-in Group Items and accessible party_details only', () async {
      final fakeCache = _FakeAttachmentCacheService();
      final groupSync = OfflineSyncService(repo: repo, attachmentCache: fakeCache);

      final now = DateTime(2026, 5, 1);
      final partyA = Trip(
        id: 'trip_party_a',
        title: 'Alice Japan',
        destination: 'Tokyo',
        startDate: DateTime(2026, 6, 1),
        endDate: DateTime(2026, 6, 5),
        inviteCode: 'ALICE-1',
        ownerId: 'user_alice',
        members: const {'user_alice': MemberRole.owner},
        attachments: const ['https://example.com/personal_trip.pdf'],
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(partyA);

      final group = TripGroup(
        id: 'grp_offline_1',
        title: 'Japan Friends',
        destination: 'Tokyo',
        startDate: DateTime(2026, 6, 1),
        endDate: DateTime(2026, 6, 5),
        inviteCode: 'GRP-OFF1',
        createdByUserId: 'user_alice',
        memberUserIds: const ['user_alice'],
        partyTrips: const {},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTripGroup(
        group: group,
        initialPartyTrip: partyA,
        partyDisplayName: 'Alice',
        partyColorHex: '#3B82F6',
      );

      // Personal activity + opted-in group stay, flight, activity + opted-out group activity
      await repo.addActivity(Activity(
        id: 'act_personal',
        tripId: 'trip_party_a',
        title: 'Personal Cafe',
        date: DateTime(2026, 6, 2),
        startTime: '09:00',
        attachments: const ['https://example.com/personal_act.pdf'],
      ));

      final baseGroupStay = Stay(
        id: 'stay_group_1',
        tripId: 'trip_party_a',
        name: 'Shared Villa',
        type: StayType.hotel,
        checkInDate: DateTime(2026, 6, 1),
        checkOutDate: DateTime(2026, 6, 5),
        attachments: const ['https://example.com/shared_villa.pdf'],
      );
      await repo.addStay(baseGroupStay);
      await repo.upgradeStayToGroup(
        groupId: 'grp_offline_1',
        stay: baseGroupStay,
        ownerPartyName: 'Alice',
      );

      final baseGroupFlight = Flight(
        id: 'flight_group_1',
        tripId: 'trip_party_a',
        airline: 'ANA',
        flightNumber: 'NH7',
        departureAirport: 'SFO',
        arrivalAirport: 'NRT',
        departureTime: DateTime(2026, 6, 1, 10, 0),
        arrivalTime: DateTime(2026, 6, 2, 14, 0),
        attachments: const ['https://example.com/group_flight.pdf'],
      );
      await repo.addFlight(baseGroupFlight);
      await repo.upgradeFlightToGroup(
        groupId: 'grp_offline_1',
        flight: baseGroupFlight,
        ownerPartyName: 'Alice',
      );

      final baseGroupAct = Activity(
        id: 'act_group_1',
        tripId: 'trip_party_a',
        title: 'TeamLab Group',
        date: DateTime(2026, 6, 3),
        startTime: '14:00',
        attachments: const ['https://example.com/group_teamlab.pdf'],
      );
      await repo.addActivity(baseGroupAct);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_offline_1',
        activity: baseGroupAct,
        ownerPartyName: 'Alice',
      );

      final optedOutAct = Activity(
        id: 'act_group_opted_out',
        tripId: 'trip_party_a',
        title: 'Optional Nightclub',
        date: DateTime(2026, 6, 4),
        startTime: '22:00',
        attachments: const ['https://example.com/opted_out_ticket.pdf'],
      );
      await repo.addActivity(optedOutAct);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_offline_1',
        activity: optedOutAct,
        ownerPartyName: 'Alice',
      );
      await repo.setGroupItemParticipation(
        groupId: 'grp_offline_1',
        itemType: GroupItemType.activity,
        itemId: 'act_group_opted_out',
        partyTripId: 'trip_party_a',
        isParticipating: false,
      );

      // Party details on act_group_1:
      // 1. Alice's own private details -> MUST cache
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: 'trip_party_a',
        partyDisplayName: 'Alice',
        groupId: 'grp_offline_1',
        itemType: GroupItemType.activity,
        itemId: 'act_group_1',
        isSharedWithGroup: false,
        attachments: const ['https://example.com/alice_private_qr.pdf'],
        updatedAt: now,
      ));
      // 2. Bob's shared details -> MUST cache
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: 'trip_party_b',
        partyDisplayName: 'Bob',
        groupId: 'grp_offline_1',
        itemType: GroupItemType.activity,
        itemId: 'act_group_1',
        isSharedWithGroup: true,
        attachments: const ['https://example.com/bob_shared_qr.pdf'],
        updatedAt: now,
      ));
      // 3. Carol's private details -> MUST NOT cache
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: 'trip_party_c',
        partyDisplayName: 'Carol',
        groupId: 'grp_offline_1',
        itemType: GroupItemType.activity,
        itemId: 'act_group_1',
        isSharedWithGroup: false,
        attachments: const ['https://example.com/carol_private_secret.pdf'],
        updatedAt: now,
      ));

      final status = await groupSync.prefetchTripForOffline('trip_party_a');

      expect(status.isDownloaded, isTrue);
      expect(status.groupItemsCount, equals(3));
      expect(status.staysCount, equals(1));
      expect(status.flightsCount, equals(1));
      expect(status.activitiesCount, equals(2)); // personal + opted-in group
      expect(status.totalAttachments, equals(7));
      expect(status.cachedAttachments, equals(7));

      expect(await fakeCache.isCached('https://example.com/personal_trip.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/personal_act.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/shared_villa.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/group_flight.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/group_teamlab.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/alice_private_qr.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/bob_shared_qr.pdf'), isTrue);
      expect(await fakeCache.isCached('https://example.com/opted_out_ticket.pdf'), isFalse);
      expect(await fakeCache.isCached('https://example.com/carol_private_secret.pdf'), isFalse);

      await groupSync.removeTripOfflineCache('trip_party_a');
      expect(await fakeCache.isCached('https://example.com/group_teamlab.pdf'), isFalse);
      expect(await fakeCache.isCached('https://example.com/bob_shared_qr.pdf'), isFalse);
    });

    test('a dissolved group is treated as solo: only personal attachments', () async {
      final repo = MockTripRepository();
      final now = DateTime(2026, 9, 1);
      final trip = Trip(
        id: 'trip_left_behind',
        title: 'Rome',
        destination: 'Rome',
        startDate: now,
        endDate: now,
        ownerId: 'user_current',
        inviteCode: 'ROM-1',
        members: const {'user_current': MemberRole.owner},
        attachments: const ['mine.pdf'],
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_gone',
          title: 'Rome crew',
          destination: 'Rome',
          startDate: now,
          endDate: now,
          inviteCode: 'GRP-GONE',
          createdByUserId: 'uid_other',
          memberUserIds: const ['uid_other'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.linkTripToGroup(
        groupId: 'grp_gone',
        trip: trip,
        partyDisplayName: 'Us',
        partyColorHex: '#0D9488',
      );
      final activity = Activity(
        id: 'act_group',
        tripId: trip.id,
        date: now,
        startTime: '10:00',
        title: 'Forum',
        attachments: const ['group.pdf'],
      );
      await repo.addActivity(activity);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_gone',
        activity: activity,
        ownerPartyName: 'Us',
      );
      final service = OfflineSyncService(repo: repo);
      expect((await service.checkTripStatus(trip.id)).groupItemsCount, 1);

      await repo.deleteOrDissolveTripGroup('grp_gone');
      expect((await repo.getTripById(trip.id))!.isInGroup, isTrue);
      final status = await OfflineSyncService(repo: repo).checkTripStatus(trip.id);
      expect(status.groupItemsCount, 0);
      expect(status.totalAttachments, 1);
    });
  });
}
