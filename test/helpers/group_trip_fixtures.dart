import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';

const me = 'user_current';
const maya = 'uid_maya';
const leo = 'uid_leo';

const mobile = Size(390, 844);
const desktop = Size(1200, 900);

/// The plain mock returns every trip to every user. Group roles depend on which
/// trips are the user's own, so this one filters like Firestore does.
class UserScopedTripRepository extends MockTripRepository {
  @override
  Stream<List<Trip>> watchTripsForUser(String userId) =>
      super.watchTripsForUser(userId).map(
            (trips) =>
                trips.where((t) => t.getRole(userId) != null).toList(),
          );
}

Trip buildTrip(
  String id,
  String ownerId, {
  String? title,
  Map<String, MemberRole> others = const {},
}) {
  final now = DateTime(2026, 9, 1);
  return Trip(
    id: id,
    title: title ?? 'Trip $id',
    destination: 'Lisbon',
    startDate: DateTime(2027, 5, 2),
    endDate: DateTime(2027, 5, 8),
    ownerId: ownerId,
    inviteCode: 'T-$id',
    members: {ownerId: MemberRole.owner, ...others},
    createdAt: now,
    updatedAt: now,
  );
}

TripGroup buildGroup(
  String id, {
  String ownerId = me,
  String title = 'Lisbon 2027',
  DateTime? startDate,
}) {
  final now = DateTime(2026, 9, 1);
  final start = startDate ?? DateTime(2027, 5, 1);
  return TripGroup(
    id: id,
    title: title,
    destination: 'Lisbon',
    startDate: start,
    endDate: start.add(const Duration(days: 9)),
    inviteCode: 'GRP-${id.toUpperCase()}',
    createdByUserId: ownerId,
    memberUserIds: [ownerId],
    partyTrips: const {},
    createdAt: now,
    updatedAt: now,
  );
}

extension GroupRepositoryFixtures on MockTripRepository {
  Future<Trip> link(String groupId, Trip trip, String partyName) async {
    await createTrip(trip);
    await linkTripToGroup(
      groupId: groupId,
      trip: trip,
      partyDisplayName: partyName,
      partyColorHex: '#2563EB',
    );
    return (await getTripById(trip.id))!;
  }

  Future<void> addGroupStay(String groupId, String tripId, String id) async {
    final stay = Stay(
      id: id,
      tripId: tripId,
      type: StayType.rental,
      name: 'Alfama House',
      checkInDate: DateTime(2027, 5, 2),
      checkOutDate: DateTime(2027, 5, 5),
      notes: 'Key under the mat',
      links: const ['https://example.com/house'],
      attachments: const ['Booking.pdf|https://example.com/b.pdf'],
    );
    await addStay(stay);
    await upgradeStayToGroup(
      groupId: groupId,
      stay: stay,
      ownerPartyName: 'Owner party',
    );
  }
}

Future<void> pumpGroupApp(
  WidgetTester tester, {
  required MockTripRepository repo,
  required Widget home,
  String userId = me,
  Size size = mobile,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tripRepositoryProvider.overrideWithValue(repo),
        currentUserIdProvider.overrideWithValue(userId),
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A group that [me] coordinates, with [maya] as co-manager if [coManager].
Future<TripGroup> seedCoordinated(
  MockTripRepository repo, {
  List<String> travelers = const ['Leo'],
  bool coManager = false,
}) async {
  final at = DateTime(2026, 9, 1);
  await repo.createTripGroup(
    group: buildGroup('g').copyWith(
      mode: GroupMode.coordinated,
      coordinators: {me: GroupCoordinator(name: 'Alex', joinedAt: at)},
    ),
  );
  if (coManager) {
    await repo.inviteCoordinator(PersonalInvite(
      code: 'C-MAYA',
      groupId: 'g',
      title: 'Lisbon 2027',
      createdBy: me,
      coordinatorNames: const ['Alex'],
      createdAt: DateTime.now(),
    ));
    await repo.acceptCoordinatorInvite('C-MAYA', maya, name: 'Maya');
  }
  for (final name in travelers) {
    final id = name.toLowerCase();
    await repo.addCoordinatedTrip(
      groupId: 'g',
      trip: buildTrip('t_$id', me, title: 'Lisbon')
          .copyWith(travelers: [Traveler(id: 'p_$id', name: name)]),
      partyName: name,
      partyColorHex: '#2563EB',
      emails: {'p_$id': '$id@example.test'},
    );
  }
  return (await repo.getTripGroup('g'))!;
}

PersonalInvite inviteFor(Trip trip, String code, {String by = me, DateTime? at}) =>
    PersonalInvite(
      code: code,
      tripId: trip.id,
      travelerId: trip.travelers.first.id,
      travelerName: trip.travelers.first.name,
      title: trip.title,
      groupId: trip.groupId,
      createdBy: by,
      createdAt: at ?? DateTime.now(),
    );
