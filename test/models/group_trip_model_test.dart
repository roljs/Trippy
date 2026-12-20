import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';

void main() {
  group('GroupTrip Models', () {
    test('TripGroup roundtrip serialization and invite preview', () {
      final now = DateTime(2026, 10, 1, 10, 0);
      final partyA = GroupPartySummary(
        tripId: 'trip_a',
        displayName: 'Alex & Sam',
        colorHex: '#0D9488',
        memberIds: const ['uid_alex', 'uid_sam'],
        defaultVisibility: GroupVisibilityDefault.shared,
        joinedAt: now,
      );
      final partyB = GroupPartySummary(
        tripId: 'trip_b',
        displayName: 'Maya',
        colorHex: '#2563EB',
        memberIds: const ['uid_maya'],
        defaultVisibility: GroupVisibilityDefault.private,
        joinedAt: now.add(const Duration(hours: 2)),
      );

      final group = TripGroup(
        id: 'grp_japan_2026',
        title: 'Japan Friends 2026',
        destination: 'Tokyo & Kyoto',
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 14),
        inviteCode: 'GRP-7K9X',
        createdByUserId: 'uid_alex',
        memberUserIds: const ['uid_alex', 'uid_sam', 'uid_maya'],
        partyTrips: {'trip_a': partyA, 'trip_b': partyB},
        createdAt: now,
        updatedAt: now,
      );

      final decoded = TripGroup.fromMap(group.toMap());
      expect(decoded.id, 'grp_japan_2026');
      expect(decoded.inviteCode, 'GRP-7K9X');
      expect(decoded.partyTrips.length, 2);
      expect(decoded.partyForTrip('trip_a')?.initials, 'AS');
      expect(decoded.partyForTrip('trip_b')?.initials, 'MA');
      expect(decoded.hasMember('uid_sam'), isTrue);
      expect(decoded.hasMember('uid_stranger'), isFalse);

      final preview = decoded.toInvitePreview();
      final decodedPreview = GroupInvitePreview.fromMap(preview.toMap());
      expect(decodedPreview.inviteCode, 'GRP-7K9X');
      expect(decodedPreview.hostPartyName, 'Alex & Sam');
      expect(decodedPreview.partyCount, 2);
    });

    test('GroupPartyDetails roundtrip, summaryHint, and privacy default', () {
      final now = DateTime(2026, 10, 1, 12, 0);
      final details = GroupPartyDetails(
        partyTripId: 'trip_a',
        partyDisplayName: 'Alex & Sam',
        groupId: 'grp_1',
        itemType: GroupItemType.flight,
        itemId: 'flt_1',
        isSharedWithGroup: true,
        seat: '14A',
        confirmationRef: 'PNR123',
        notes: 'Window seat',
        links: const ['Airline|https://ana.co.jp'],
        attachments: const ['Boarding.pdf|https://example.com/b.pdf'],
        updatedAt: now,
      );

      expect(details.hasAnyContent, isTrue);
      expect(details.summaryHint, 'Seat 14A • 1 file');

      final decoded = GroupPartyDetails.fromMap(details.toMap());
      expect(decoded.isSharedWithGroup, isTrue);
      expect(decoded.seat, '14A');
      expect(decoded.itemType, GroupItemType.flight);
      expect(decoded.attachments.length, 1);

      final empty = GroupPartyDetails(
        partyTripId: 'trip_b',
        partyDisplayName: 'Maya',
        groupId: 'grp_1',
        itemType: GroupItemType.activity,
        itemId: 'act_1',
        updatedAt: now,
      );
      expect(empty.hasAnyContent, isFalse);
      expect(empty.isSharedWithGroup, isFalse);
    });

    test('Trip, Activity, Stay, Flight backward-compatible group fields', () {
      final legacyTrip = Trip.fromMap({
        'id': 't1',
        'title': 'Legacy Trip',
        'destination': 'Tokyo',
        'startDate': '2026-10-01T00:00:00.000',
        'endDate': '2026-10-05T00:00:00.000',
        'ownerId': 'u1',
        'inviteCode': 'ABC-123',
        'defaultInviteRole': 'editor',
        'members': {'u1': 'owner'},
        'createdAt': '2026-09-01T00:00:00.000',
        'updatedAt': '2026-09-01T00:00:00.000',
      });
      expect(legacyTrip.isInGroup, isFalse);
      expect(legacyTrip.groupDefaultVisibility, GroupVisibilityDefault.shared);

      final linkedTrip = legacyTrip.copyWith(
        groupId: 'grp_1',
        groupPartyName: 'You',
        groupPartyColor: '#0D9488',
        groupDefaultVisibility: GroupVisibilityDefault.private,
        groupMemberUserIds: const ['u1', 'u2'],
      );
      final roundtripTrip = Trip.fromMap(linkedTrip.toMap());
      expect(roundtripTrip.isInGroup, isTrue);
      expect(roundtripTrip.groupPartyName, 'You');
      expect(roundtripTrip.groupDefaultVisibility, GroupVisibilityDefault.private);
      expect(roundtripTrip.copyWith(clearGroup: true).isInGroup, isFalse);

      final act = Activity.fromMap({
        'id': 'a1',
        'tripId': 't1',
        'date': '2026-10-01T00:00:00.000',
        'startTime': '18:00',
        'title': 'Group Dinner',
        'category': 'dining',
        'bookingStatus': 'planned',
        'isCompleted': false,
      });
      expect(act.isVisibleToGroup, isTrue);
      expect(act.isGroupItem, isFalse);

      final groupAct = act.copyWith(
        groupId: 'grp_1',
        ownerTripId: 't1',
        ownerPartyName: 'Alex & Sam',
        participantTripIds: const ['t1', 't2'],
        excludedTripIds: const ['t2'],
      );
      final decodedAct = Activity.fromMap(groupAct.toMap());
      expect(decodedAct.isGroupItem, isTrue);
      expect(decodedAct.appliesToParty('t1'), isTrue);
      expect(decodedAct.appliesToParty('t2'), isFalse);
      expect(decodedAct.appliesToParty('t3'), isFalse);
      expect(decodedAct.copyWith(clearGroupItemFields: true).isGroupItem, isFalse);

      final stay = Stay(
        id: 's1',
        tripId: 't1',
        type: StayType.rental,
        name: 'Shared Kyoto Airbnb',
        checkInDate: DateTime(2026, 10, 1),
        checkOutDate: DateTime(2026, 10, 4),
        isVisibleToGroup: false,
        groupId: 'grp_1',
        ownerTripId: 't1',
        ownerPartyName: 'Alex & Sam',
        excludedTripIds: const ['t3'],
      );
      final decodedStay = Stay.fromMap(stay.toMap());
      expect(decodedStay.isVisibleToGroup, isFalse);
      expect(decodedStay.isGroupItem, isTrue);
      expect(decodedStay.appliesToParty('t2'), isTrue);
      expect(decodedStay.appliesToParty('t3'), isFalse);

      final flight = Flight(
        id: 'f1',
        tripId: 't1',
        airline: 'ANA',
        flightNumber: 'NH203',
        departureAirport: 'SEA',
        arrivalAirport: 'HND',
        departureTime: DateTime(2026, 10, 1, 12, 0),
        arrivalTime: DateTime(2026, 10, 2, 14, 0),
        groupId: 'grp_1',
        ownerTripId: 't1',
        ownerPartyName: 'Alex & Sam',
      );
      final decodedFlight = Flight.fromMap(flight.toMap());
      expect(decodedFlight.isGroupItem, isTrue);
      expect(decodedFlight.appliesToParty('t2'), isTrue);
    });

    test('legacy group without owner or status reads as creator-owned and active', () {
      final legacy = <String, dynamic>{
        'id': 'g',
        'title': 'Old group',
        'destination': 'Rome',
        'startDate': '2026-10-01T00:00:00.000',
        'endDate': '2026-10-05T00:00:00.000',
        'inviteCode': 'GRP-OLD1',
        'createdByUserId': 'uid_alex',
        'memberUserIds': ['uid_alex'],
        'partyTrips': <String, dynamic>{},
      };
      final group = TripGroup.fromMap(legacy);
      expect(group.effectiveOwnerUserId, 'uid_alex');
      expect(group.isDissolved, isFalse);
      expect(GroupInvitePreview.fromMap(legacy).isDissolved, isFalse);

      final saved = group.toMap();
      expect(saved['ownerUserId'], 'uid_alex');
      expect(saved['status'], 'active');
    });

    test('owner and status round-trip, and the creator is not kept as a member', () {
      final now = DateTime(2026, 10, 1);
      final group = TripGroup(
        id: 'g',
        title: 'G',
        destination: 'Rome',
        startDate: now,
        endDate: now,
        inviteCode: 'GRP-1111',
        createdByUserId: 'uid_alex',
        ownerUserId: 'uid_maya',
        status: TripGroupStatus.dissolved,
        memberUserIds: const ['uid_maya'],
        partyTrips: const {},
        createdAt: now,
        updatedAt: now,
      );
      final decoded = TripGroup.fromMap(group.toMap());
      expect(decoded.effectiveOwnerUserId, 'uid_maya');
      expect(decoded.isDissolved, isTrue);
      expect(decoded.memberUserIds, ['uid_maya']);
      expect(decoded.hasMember('uid_alex'), isFalse);
      expect(
        GroupInvitePreview.fromMap(group.toInvitePreview().toMap()).isDissolved,
        isTrue,
      );
    });
  });
}
