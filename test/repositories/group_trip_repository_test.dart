import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';

void main() {
  group('MockTripRepository Group Trip Operations', () {
    late MockTripRepository repo;
    late Trip tripA;
    late Trip tripB;

    setUp(() async {
      repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);
      tripA = Trip(
        id: 'trip_party_a',
        title: 'Japan - Alex & Sam',
        destination: 'Tokyo & Kyoto',
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 7),
        ownerId: 'uid_alex',
        inviteCode: 'AAA-111',
        members: const {
          'uid_alex': MemberRole.owner,
          'uid_sam': MemberRole.editor,
        },
        createdAt: now,
        updatedAt: now,
      );
      tripB = Trip(
        id: 'trip_party_b',
        title: 'Japan - Maya',
        destination: 'Tokyo & Kyoto',
        startDate: DateTime(2026, 10, 3),
        endDate: DateTime(2026, 10, 9),
        ownerId: 'uid_maya',
        inviteCode: 'BBB-222',
        members: const {'uid_maya': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(tripA);
      await repo.createTrip(tripB);
    });

    test('create group, invite preview lookup, join, and couple member sync', () async {
      final now = DateTime(2026, 10, 1);
      final group = await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_1',
          title: 'Japan Friends 2026',
          destination: 'Tokyo & Kyoto',
          startDate: DateTime(2026, 10, 1),
          endDate: DateTime(2026, 10, 10),
          inviteCode: 'grp-9999',
          createdByUserId: 'uid_alex',
          memberUserIds: const ['uid_alex', 'uid_sam'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: tripA,
        partyDisplayName: 'Alex & Sam',
        partyColorHex: '#0D9488',
      );

      expect(group.inviteCode, 'GRP-9999');
      expect(group.partyTrips.keys, contains('trip_party_a'));

      final preview = await repo.getGroupInviteByCode('grp-9999');
      expect(preview, isNotNull);
      expect(preview!.title, 'Japan Friends 2026');
      expect(preview.hostPartyName, 'Alex & Sam');
      expect(preview.partyCount, 1);

      final joined = await repo.joinTripGroup(
        inviteCode: 'GRP-9999',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
        defaultVisibility: GroupVisibilityDefault.private,
      );
      expect(joined, isNotNull);
      expect(joined!.partyTrips.length, 2);
      expect(joined.memberUserIds, containsAll(['uid_alex', 'uid_sam', 'uid_maya']));

      // Sync a new co-editor joining Party A's couple trip
      final joinedCouple = await repo.joinTripWithCode('AAA-111', 'uid_partner');
      expect(joinedCouple, isTrue);
      final refreshedGroup = await repo.getTripGroup('grp_1');
      expect(refreshedGroup!.memberUserIds, contains('uid_partner'));
      expect(refreshedGroup.partyTrips['trip_party_a']!.memberIds, contains('uid_partner'));
    });

    test('peer visible queries exclude private items while preserving visible items', () async {
      await repo.addActivity(Activity(
        id: 'act_pub',
        tripId: tripA.id,
        date: DateTime(2026, 10, 2),
        startTime: '10:00',
        title: 'Public Museum',
        isVisibleToGroup: true,
      ));
      await repo.addActivity(Activity(
        id: 'act_priv',
        tripId: tripA.id,
        date: DateTime(2026, 10, 2),
        startTime: '14:00',
        title: 'Private Spa',
        isVisibleToGroup: false,
      ));

      final all = await repo.getActivities(tripA.id);
      expect(all.length, 2);

      final peerVisible = await repo.getPeerVisibleActivities(tripA.id);
      expect(peerVisible.length, 1);
      expect(peerVisible.first.id, 'act_pub');
    });

    test('upgrade, opt-out, transfer ownership, downgrade, and leave safeguard', () async {
      final now = DateTime(2026, 10, 1);
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_2',
          title: 'Japan Group',
          destination: 'Japan',
          startDate: DateTime(2026, 10, 1),
          endDate: DateTime(2026, 10, 10),
          inviteCode: 'GRP-2222',
          createdByUserId: 'uid_alex',
          memberUserIds: const ['uid_alex'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: tripA,
        partyDisplayName: 'Alex & Sam',
        partyColorHex: '#0D9488',
      );
      await repo.joinTripGroup(
        inviteCode: 'GRP-2222',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );

      final stay = Stay(
        id: 'stay_airbnb',
        tripId: tripA.id,
        type: StayType.rental,
        name: 'Kyoto Machiya House',
        checkInDate: DateTime(2026, 10, 3),
        checkOutDate: DateTime(2026, 10, 6),
        linkedActivityIds: const ['act_checkin'],
      );
      await repo.addStay(stay);
      await repo.addActivity(Activity(
        id: 'act_checkin',
        tripId: tripA.id,
        date: DateTime(2026, 10, 3),
        startTime: '15:00',
        title: 'Check-in Kyoto House',
        category: ActivityCategory.stay,
        stayId: stay.id,
      ));

      // Upgrade stay -> linked check-in stays personal!
      final promoted = await repo.upgradeStayToGroup(
        groupId: 'grp_2',
        stay: stay,
        ownerPartyName: 'Alex & Sam',
      );
      expect(promoted.isGroupItem, isTrue);
      expect((await repo.getStays(tripA.id)).isEmpty, isTrue);
      expect((await repo.getGroupStays('grp_2')).length, 1);
      expect((await repo.getActivities(tripA.id)).length, 1);
      expect((await repo.getGroupActivities('grp_2')).isEmpty, isTrue);

      // Maya opts out of shared Airbnb
      await repo.setGroupItemParticipation(
        groupId: 'grp_2',
        itemType: GroupItemType.stay,
        itemId: stay.id,
        partyTripId: tripB.id,
        isParticipating: false,
      );
      final afterOptOut = (await repo.getGroupStays('grp_2')).first;
      expect(afterOptOut.appliesToParty(tripB.id), isFalse);
      expect(afterOptOut.appliesToParty(tripA.id), isTrue);

      // Party A cannot leave while owning the Group Stay
      final owned = await repo.getOwnedGroupItems('grp_2', tripA.id);
      expect(owned.length, 1);
      expect(
        () => repo.leaveTripGroup(groupId: 'grp_2', tripId: tripA.id),
        throwsStateError,
      );

      // Transfer ownership to Maya, then Party A can leave cleanly
      await repo.transferGroupItemOwnership(
        groupId: 'grp_2',
        itemType: GroupItemType.stay,
        itemId: stay.id,
        newOwnerTripId: tripB.id,
        newOwnerPartyName: 'Maya',
      );
      expect((await repo.getOwnedGroupItems('grp_2', tripA.id)), isEmpty);
      await repo.leaveTripGroup(groupId: 'grp_2', tripId: tripA.id);
      expect((await repo.getTripById(tripA.id))!.isInGroup, isFalse);

      // Maya downgrades stay back to her personal trip
      final currentGroupStay = (await repo.getGroupStays('grp_2')).first;
      final demoted = await repo.downgradeGroupStay(
        groupId: 'grp_2',
        groupStay: currentGroupStay,
        targetTripId: tripB.id,
      );
      expect(demoted.isGroupItem, isFalse);
      expect(demoted.isVisibleToGroup, isTrue);
      expect((await repo.getStays(tripB.id)).length, 1);
      expect((await repo.getGroupStays('grp_2')).isEmpty, isTrue);
    });

    test('shareable personal details respect Private vs Shared with Group', () async {
      final now = DateTime(2026, 10, 1);
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: tripA.id,
        partyDisplayName: 'Alex & Sam',
        groupId: 'grp_1',
        itemType: GroupItemType.flight,
        itemId: 'flt_1',
        isSharedWithGroup: true,
        seat: '14A',
        attachments: const ['Boarding.pdf|https://example.com/a.pdf'],
        updatedAt: now,
      ));
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: tripB.id,
        partyDisplayName: 'Maya',
        groupId: 'grp_1',
        itemType: GroupItemType.flight,
        itemId: 'flt_1',
        isSharedWithGroup: false,
        seat: '22C',
        updatedAt: now,
      ));

      final accessibleByA = await repo.getAccessibleGroupPartyDetails(
        groupId: 'grp_1',
        itemType: GroupItemType.flight,
        itemId: 'flt_1',
        myPartyTripId: tripA.id,
      );
      // Party A sees only their own (shared) details, NOT Maya's private details
      expect(accessibleByA.length, 1);
      expect(accessibleByA.first.partyTripId, tripA.id);

      final accessibleByB = await repo.getAccessibleGroupPartyDetails(
        groupId: 'grp_1',
        itemType: GroupItemType.flight,
        itemId: 'flt_1',
        myPartyTripId: tripB.id,
      );
      // Party B sees their own private details AND Party A's shared details
      expect(accessibleByB.length, 2);
    });
  });
}
