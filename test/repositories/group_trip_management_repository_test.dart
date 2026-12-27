import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  late MockTripRepository repo;

  setUp(() => repo = MockTripRepository());

  Future<TripGroup> group(String id) async => (await repo.getTripGroup(id))!;

  group_('create and link', () {
    test('creates a group with no trip', () async {
      final created = await repo.createTripGroup(group: buildGroup('g'));
      expect(created.partyTrips, isEmpty);
      expect(created.memberUserIds, [me]);
      expect(created.effectiveOwnerUserId, me);
      final invite = await repo.getGroupInviteByCode('GRP-G');
      expect(invite!.partyCount, 0);
    });

    test('rejects an end date before the start date', () async {
      final bad = buildGroup('g').copyWith(endDate: DateTime(2027, 4, 1));
      expect(() => repo.createTripGroup(group: bad), throwsArgumentError);
    });

    test('links a trip later, and refuses one that is already linked',
        () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.createTripGroup(group: buildGroup('other'));
      final linked = await repo.link('g', buildTrip('a', me), 'Us');
      expect(linked.groupId, 'g');
      expect((await group('g')).partyTrips.keys, ['a']);

      // Even when the caller holds a copy from before the trip was linked.
      expect(
        () => repo.linkTripToGroup(
          groupId: 'other',
          trip: buildTrip('a', me),
          partyDisplayName: 'Us',
          partyColorHex: '#0D9488',
        ),
        throwsStateError,
      );
    });
  });

  group_('what the group knows about a trip', () {
    test('title, dates and owner come with linking and stay up to date',
        () async {
      await repo.createTripGroup(group: buildGroup('g'));
      final trip = await repo.link('g', buildTrip('m', maya), 'Maya');
      var party = (await group('g')).partyTrips['m']!;
      expect(party.tripTitle, 'Trip m');
      expect(party.tripStartDate, DateTime(2027, 5, 2));
      expect(party.tripOwnerId, maya);

      await repo.updateTrip(
        trip.copyWith(title: 'Longer', endDate: DateTime(2027, 5, 9)),
      );
      party = (await group('g')).partyTrips['m']!;
      expect(party.tripTitle, 'Longer');
      expect(party.tripEndDate, DateTime(2027, 5, 9));
      expect(party.displayName, 'Maya');
      expect(
        GroupPartySummary.fromMap(party.toMap()).toMap(),
        party.toMap(),
      );
    });

    test('an entry from an older version says nothing', () {
      final party = GroupPartySummary.fromMap({'tripId': 'm'});
      expect(party.tripTitle, isNull);
      expect(party.tripStartDate, isNull);
      expect(party.toMap().containsKey('tripTitle'), isFalse);
    });
  });

  test('an old copy of a trip brings back neither people, code nor group',
      () async {
    await repo.createTripGroup(group: buildGroup('g'));
    final old = await repo.link(
      'g',
      buildTrip('m', maya, others: {leo: MemberRole.editor}),
      'Maya',
    );
    await repo.leaveTrip('m', leo);
    await repo.resetTripInviteCode(
        (await repo.getTripById('m'))!, 'TRIP-NEW');
    await repo.leaveTripGroup(groupId: 'g', tripId: 'm');

    await repo.updateTrip(old.copyWith(title: 'Edited offline'));

    final now = (await repo.getTripById('m'))!;
    expect(now.title, 'Edited offline');
    expect(now.members.keys, [maya]);
    expect(now.inviteCode, 'TRIP-NEW');
    expect(now.isInGroup, isFalse);
  });

  group_('watchGroupsForUser', () {
    test('lists only the user\'s groups by start date, then title', () async {
      await repo.createTripGroup(
        group: buildGroup('late', startDate: DateTime(2027, 8)),
      );
      await repo.createTripGroup(group: buildGroup('b', title: 'Beta'));
      await repo.createTripGroup(group: buildGroup('a', title: 'Alpha'));
      await repo.createTripGroup(group: buildGroup('theirs', ownerId: maya));
      final groups = await repo.watchGroupsForUser(me).first;
      expect(groups.map((g) => g.id), ['a', 'b', 'late']);
    });
  });

  group_('joining a linked trip by its code', () {
    test('adds the traveller to the group, and keeps an existing role',
        () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me), 'Us');
      expect(await repo.joinTripWithCode('T-a', maya), isTrue);
      expect((await group('g')).hasMember(maya), isTrue);

      expect(await repo.joinTripWithCode('T-a', me), isTrue);
      expect((await repo.getTripById('a'))!.getRole(me), MemberRole.owner);
    });
  });

  group_('edit and transfer', () {
    test('edits details and refreshes the invite, not the trips', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me), 'Us');
      await repo.updateTripGroupDetails(
        'g',
        title: 'Porto 2027',
        destination: 'Porto',
        startDate: DateTime(2027, 6, 1),
        endDate: DateTime(2027, 6, 5),
      );
      expect((await group('g')).title, 'Porto 2027');
      final invite = (await repo.getGroupInviteByCode('GRP-G'))!;
      expect(invite.destination, 'Porto');
      expect(invite.startDate, DateTime(2027, 6, 1));
      expect((await repo.getTripById('a'))!.startDate, DateTime(2027, 5, 2));
    });

    test('previous owner stays a member only with a linked trip', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('m', maya), 'Maya');
      await repo.transferGroupOwnership('g', maya);
      final after = await group('g');
      expect(after.effectiveOwnerUserId, maya);
      expect(after.createdByUserId, me);
      expect(after.hasMember(me), isFalse);
    });

    test('only a linked party can become owner', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      expect(() => repo.transferGroupOwnership('g', maya), throwsStateError);
    });
  });

  group_('membership after leaving', () {
    test('owner stays after the last party leaves; a non-owner does not',
        () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me), 'Us');
      await repo.link('g', buildTrip('m', maya), 'Maya');
      await repo.leaveTripGroup(groupId: 'g', tripId: 'm');
      expect((await group('g')).memberUserIds, [me]);
      await repo.leaveTripGroup(groupId: 'g', tripId: 'a');
      final empty = await group('g');
      expect(empty.partyTrips, isEmpty);
      expect(empty.memberUserIds, [me]);
    });
  });

  group_('delete and dissolve', () {
    test('an empty group and its invite are deleted', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.deleteOrDissolveTripGroup('g');
      expect(await repo.getTripGroup('g'), isNull);
      expect(await repo.getGroupInviteByCode('GRP-G'), isNull);
    });

    Future<void> dissolveWithThreeParties() async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me), 'Us');
      await repo.link('g', buildTrip('m', maya), 'Maya');
      await repo.link('g', buildTrip('l', leo), 'Leo');
      await repo.addGroupStay('g', 'm', 'stay_m');
      for (final (tripId, seat) in [('a', '1A'), ('l', '2B')]) {
        await repo.saveGroupPartyDetails(GroupPartyDetails(
          partyTripId: tripId,
          partyDisplayName: tripId,
          groupId: 'g',
          itemType: GroupItemType.stay,
          itemId: 'stay_m',
          seat: seat,
          updatedAt: DateTime(2026),
        ));
      }
      await repo.deleteOrDissolveTripGroup('g');
    }

    test('three parties: owner is unlinked now, the others on cleanup',
        () async {
      await dissolveWithThreeParties();
      final dissolved = await group('g');
      expect(dissolved.isDissolved, isTrue);
      expect(dissolved.partyTrips.keys, unorderedEquals(['m', 'l']));
      expect((await repo.getTripById('a'))!.isInGroup, isFalse);
      expect((await repo.getTripById('m'))!.isInGroup, isTrue);

      // The owner cannot finish the job for other people's trips.
      await repo.deleteOrDissolveTripGroup('g');
      expect((await group('g')).partyTrips.length, 2);

      await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'm');
      final stay = (await repo.getStays('m')).single;
      expect(stay.id, 'stay_m');
      expect(stay.isGroupItem, isFalse);
      expect(stay.notes, 'Key under the mat');
      expect(stay.links, hasLength(1));
      expect(stay.attachments, hasLength(1));
      expect(await repo.getGroupStays('g'), isEmpty);
      expect(
        await repo.getAccessibleGroupPartyDetails(
          groupId: 'g',
          itemType: GroupItemType.stay,
          itemId: 'stay_m',
          myPartyTripId: 'l',
        ),
        isEmpty,
      );

      await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'l');
      await repo.deleteOrDissolveTripGroup('g');
      expect(await repo.getTripGroup('g'), isNull);
    });

    test('rerunning after a partial failure does not duplicate items',
        () async {
      await dissolveWithThreeParties();
      // As if the copy was written but the Group Item delete never happened.
      final groupStay = (await repo.getGroupStays('g')).single;
      await repo.addStay(
        groupStay.copyWith(tripId: 'm', clearGroupItemFields: true),
      );
      await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'm');
      await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'm');
      expect(await repo.getStays('m'), hasLength(1));
      expect((await repo.getTripById('m'))!.isInGroup, isFalse);
    });

    test('cleanup leaves an active group alone', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me), 'Us');
      final unlinked =
          await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'a');
      expect(unlinked, isFalse);
      expect((await repo.getTripById('a'))!.groupId, 'g');
    });

    test('a trip linked to a missing group is unlinked', () async {
      await repo.createTrip(buildTrip('a', me).copyWith(groupId: 'vanished'));
      await repo.cleanupDissolvedGroupForTrip(
        groupId: 'vanished',
        tripId: 'a',
      );
      expect((await repo.getTripById('a'))!.isInGroup, isFalse);
    });

    test('a party whose trip was deleted does not block deletion', () async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('m', maya), 'Maya');
      await repo.deleteTrip('m');
      await repo.deleteOrDissolveTripGroup('g');
      expect(await repo.getTripGroup('g'), isNull);
    });

    test('nobody can join, link to, or edit a dissolved group', () async {
      await dissolveWithThreeParties();
      expect(await repo.getGroupInviteByCode('GRP-G'), isNull);
      final late = buildTrip('late', 'uid_late');
      expect(
        () => repo.joinTripGroup(
          inviteCode: 'GRP-G',
          partyTrip: late,
          partyDisplayName: 'Late',
          partyColorHex: '#0D9488',
        ),
        throwsStateError,
      );
      expect(
        () => repo.transferGroupOwnership('g', maya),
        throwsStateError,
      );
    });

    test('saving a trip still linked to a dissolved group keeps it dissolved',
        () async {
      await dissolveWithThreeParties();
      await repo.updateTrip((await repo.getTripById('m'))!);
      expect((await group('g')).isDissolved, isTrue);
      expect(await repo.getGroupInviteByCode('GRP-G'), isNull);
    });
  });
}

/// `group` is taken by the local lookup helper above.
void group_(String name, void Function() body) => group(name, body);
