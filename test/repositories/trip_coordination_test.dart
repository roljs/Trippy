import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/account_deletion.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  late MockTripRepository repo;
  setUp(() => repo = UserScopedTripRepository());

  Future<Trip> trip([String id = 't_leo']) async => (await repo.getTripById(id))!;
  Future<TripGroup> theGroup() async => (await repo.getTripGroup('g'))!;
  Future<void> joinLeo({String as = leo, String by = me}) async {
    await repo.inviteTraveler(inviteFor(await trip(), 'T-${as.toUpperCase()}', by: by));
    expect(await repo.acceptTravelerInvite('T-${as.toUpperCase()}', as), isTrue);
  }

  group('documents', () {
    test('without the new fields read as before', () {
      final old = buildTrip('a', me).toMap();
      expect(old.keys, isNot(contains('isCoordinated')));
      final read = Trip.fromMap(old);
      expect(read.isCoordinated, isFalse);
      expect(read.travelers, isEmpty);
      final oldGroup = TripGroup.fromMap(buildGroup('g').toMap());
      expect(oldGroup.mode, GroupMode.self);
      expect(oldGroup.coordinators, isEmpty);
      expect(oldGroup.isCoordinator(me), isTrue);
    });

    test('with them keep everything', () async {
      await seedCoordinated(repo, coManager: true);
      await joinLeo();
      final t = await trip();
      final copy = Trip.fromMap(t.toMap());
      expect(copy.toMap(), t.toMap());
      expect(copy.travelerUserIds, {leo: 'p_leo'});
      final g = await theGroup();
      expect(TripGroup.fromMap(g.toMap()).toMap(), g.toMap());
    });
  });

  group('travelers', () {
    test('get a trip of the group owner, private, with all coordinators', () async {
      await seedCoordinated(repo, coManager: true);
      final t = await trip();
      expect(t.ownerId, me);
      expect(t.members, {me: MemberRole.owner, maya: MemberRole.editor});
      expect(t.coordinatorIds, unorderedEquals([me, maya]));
      expect(t.groupDefaultVisibility, GroupVisibilityDefault.private);
      expect(t.travelerNames, 'Leo');
      expect((await theGroup()).partyTrips['t_leo']!.isCoordinated, isTrue);
    });

    test('adding again after a lost answer makes no second trip', () async {
      await seedCoordinated(repo);
      final again = await repo.addCoordinatedTrip(
        groupId: 'g',
        trip: buildTrip('t_leo', me),
        partyName: 'Leo',
        partyColorHex: '#2563EB',
      );
      expect(again.travelers.single.name, 'Leo');
      expect((await theGroup()).partyTrips, hasLength(1));
    });

    test('an old copy of the trip changes neither travelers nor access', () async {
      await seedCoordinated(repo);
      final old = await trip();
      await joinLeo();
      await repo.updateTrip(old.copyWith(title: 'New'));
      final t = await trip();
      expect(t.title, 'New');
      expect(t.hasJoined('p_leo'), isTrue);
    });

    test('emails stay off the trip and the group', () async {
      await seedCoordinated(repo);
      expect('${(await trip()).toMap()}${(await theGroup()).toMap()}',
          isNot(contains('example.test')));
      expect(await repo.watchTravelerEmails('g').first,
          {'t_leo': {'p_leo': 'leo@example.test'}});
      await repo.leaveTripGroup(groupId: 'g', tripId: 't_leo');
      expect(await repo.watchTravelerEmails('g').first, isEmpty);
    });

    test('removing one of two takes out who joined as them', () async {
      await seedCoordinated(repo);
      const two = [Traveler(id: 'p_leo', name: 'Leo'), Traveler(id: 'p_jo', name: 'Jo')];
      await repo.updateTravelers(await trip(), two);
      await joinLeo();
      expect((await trip()).travelerNames, 'Leo & Jo');
      await repo.updateTravelers(await trip(), [two.last]);
      expect((await trip()).getRole(leo), isNull);
      expect((await theGroup()).hasMember(leo), isFalse);
    });
  });

  group('invitation', () {
    test('works once, and shows the status', () async {
      await seedCoordinated(repo);
      final now = DateTime.now();
      expect((await trip()).statusOf('p_leo', null, now), TravelerStatus.notInvited);
      await repo.inviteTraveler(inviteFor(await trip(), 'T-1'));
      final open = (await repo.watchOpenInvites('t_leo').first)['p_leo'];
      expect((await trip()).statusOf('p_leo', open, now), TravelerStatus.invited);
      expect((await trip()).statusOf('p_leo', open, now.add(const Duration(days: 31))),
          TravelerStatus.notInvited);
      expect(await repo.acceptTravelerInvite('T-1', leo), isTrue);
      expect((await trip()).statusOf('p_leo', null, now), TravelerStatus.joined);
      expect((await trip()).getRole(leo), MemberRole.editor);
      expect((await theGroup()).hasMember(leo), isTrue);
      expect(await repo.acceptTravelerInvite('T-1', 'stranger'), isFalse);
      expect(await repo.acceptTravelerInvite('T-1', leo), isTrue);
    });

    test('a new one replaces the earlier one; expired ones are refused', () async {
      await seedCoordinated(repo);
      await repo.inviteTraveler(inviteFor(await trip(), 'T-1'));
      await repo.inviteTraveler(inviteFor(await trip(), 'T-2',
          at: DateTime.now().subtract(const Duration(days: 30))));
      expect(await repo.acceptTravelerInvite('T-1', leo), isFalse);
      expect(await repo.acceptTravelerInvite('T-2', leo), isFalse);
    });

    test('the general code does not work while coordinated', () async {
      await seedCoordinated(repo);
      final code = (await trip()).inviteCode;
      expect(await repo.joinTripWithCode(code, 'stranger'), isFalse);
    });

    test('a traveler who leaves is shown as not joined; the trip stays', () async {
      await seedCoordinated(repo);
      await joinLeo();
      await repo.leaveTrip('t_leo', leo);
      final t = await trip();
      expect(t.hasJoined('p_leo'), isFalse);
      expect(t.travelers.single.name, 'Leo');
      expect(t.ownerId, me);
    });
  });

  group('co-managers', () {
    test('reach trips from before and after they joined', () async {
      await seedCoordinated(repo, coManager: true);
      await repo.link('g', buildTrip('own', 'uid_priya'), 'Priya');
      expect((await trip()).isCoordinatedBy(maya), isTrue);
      expect((await trip('own')).getRole(maya), isNull);
      await repo.allowCoordination('own');
      expect((await trip('own')).coordinatorIds, unorderedEquals([me, maya]));
    });

    test('when removed, lose trips, codes and the group', () async {
      final g = await seedCoordinated(repo, coManager: true);
      await repo.inviteTraveler(inviteFor(await trip(), 'T-1'));
      await repo.removeCoordinator('g', maya, newGroupCode: 'GRP-NEW');
      expect((await trip()).getRole(maya), isNull);
      expect((await theGroup()).hasMember(maya), isFalse);
      expect(await repo.acceptTravelerInvite('T-1', maya), isFalse);
      expect(await repo.getGroupInviteByCode(g.inviteCode), isNull);
      await repo.syncCoordinators('g', maya);
      expect((await trip()).getRole(maya), isNull);
    });

    test('who also travel stay on that trip', () async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim'], coManager: true);
      await joinLeo(as: maya);
      await repo.removeCoordinator('g', maya, newGroupCode: 'GRP-NEW');
      expect((await trip()).getRole(maya), MemberRole.editor);
      expect((await trip('t_kim')).getRole(maya), isNull);
      expect((await theGroup()).hasMember(maya), isTrue);
    });

    test('an invitation of the co-manager ends with them', () async {
      await seedCoordinated(repo, coManager: true);
      final old = inviteFor(await trip(), 'T-1', by: maya);
      await repo.removeCoordinator('g', maya, newGroupCode: 'GRP-NEW');
      await repo.inviteTraveler(old);
      expect(await repo.acceptTravelerInvite('T-1', leo), isFalse);
    });
  });

  group('ownership', () {
    test('goes to a traveler who joined, and coordination goes on', () async {
      await seedCoordinated(repo);
      expect(() => repo.makeTravelerOwner('t_leo', leo), throwsStateError);
      await joinLeo();
      await repo.makeTravelerOwner('t_leo', leo);
      expect((await trip()).ownerId, leo);
      expect((await trip()).isCoordinatedBy(me), isTrue);
      await repo.endCoordination('t_leo');
      expect((await trip()).members, {leo: MemberRole.owner});
      expect((await theGroup()).partyTrips['t_leo']!.isCoordinated, isFalse);
    });

    test('of the group goes only to a co-manager, with the trips', () async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim'], coManager: true);
      await joinLeo();
      await repo.makeTravelerOwner('t_leo', leo);
      expect(() => repo.transferGroupOwnership('g', leo), throwsStateError);
      await repo.transferGroupOwnership('g', maya, staysCoordinator: false);
      expect((await trip('t_kim')).members, {maya: MemberRole.owner});
      expect((await trip()).members,
          {leo: MemberRole.owner, maya: MemberRole.editor});
      final g = await theGroup();
      expect(g.isOwnedBy(maya), isTrue);
      expect(g.hasMember(me), isFalse);
      expect(g.partyTrips['t_kim']!.tripOwnerId, maya);
    });

    test('a former owner can stay as co-manager', () async {
      await seedCoordinated(repo, coManager: true);
      await repo.transferGroupOwnership('g', maya);
      expect((await trip()).members,
          {maya: MemberRole.owner, me: MemberRole.editor});
      expect((await theGroup()).isCoordinator(me), isTrue);
    });

    test('taking a trip out of the group ends the coordination', () async {
      await seedCoordinated(repo, coManager: true);
      await joinLeo();
      await repo.leaveTripGroup(groupId: 'g', tripId: 't_leo');
      final t = await trip();
      expect(t.isInGroup, isFalse);
      expect(t.isCoordinated, isFalse);
      expect(t.members, {me: MemberRole.owner, leo: MemberRole.editor});
    });
  });

  group('plans of the coordinators', () {
    Future<void> dinner({List<String>? only}) => repo.updateGroupActivity(Activity(
          id: 'd',
          tripId: 'g',
          groupId: 'g',
          ownedByCoordinators: true,
          participantTripIds: only,
          date: DateTime(2027, 5, 3),
          startTime: '19:00',
          title: 'Welcome dinner',
          category: ActivityCategory.dining,
        ));

    test('do not keep a trip in the group', () async {
      await seedCoordinated(repo);
      await dinner();
      await repo.leaveTripGroup(groupId: 'g', tripId: 't_leo');
      expect((await trip()).isInGroup, isFalse);
    });

    test('are copied to every trip that takes part when the group goes', () async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim', 'Zoe']);
      await dinner(only: ['t_leo', 't_kim']);
      await repo.deleteOrDissolveTripGroup('g');
      expect(await repo.getTripGroup('g'), isNull);
      for (final (id, count) in [('t_leo', 1), ('t_kim', 1), ('t_zoe', 0)]) {
        final plans = await repo.getActivities(id);
        expect(plans, hasLength(count), reason: id);
        for (final p in plans) {
          expect(p.isGroupItem || p.ownedByCoordinators, isFalse);
          expect(p.tripId, id);
        }
      }
    });

    test('can be made from a plan of a trip', () async {
      await seedCoordinated(repo);
      final a = Activity(
        id: 'a',
        tripId: 't_leo',
        date: DateTime(2027, 5, 3),
        startTime: '10:00',
        title: 'Tram 28',
        category: ActivityCategory.attraction,
      );
      await repo.addActivity(a);
      await repo.upgradeActivityToGroup(
        groupId: 'g',
        activity: a,
        ownerPartyName: 'Trip Coordinator',
        ownedByCoordinators: true,
      );
      final shared = (await repo.getGroupActivities('g')).single;
      expect(shared.ownedByCoordinators, isTrue);
      expect(shared.ownerTripId, isNull);
      expect(shared.tripId, 'g');
      expect(await repo.getActivities('t_leo'), isEmpty);
    });
  });

  group('deleting an account', () {
    AccountDeletion deletion() => AccountDeletion(
        trips: repo,
        removeFiles: (_) async {},
        removeOwnData: (_) async {},
        removeTravelDocuments: () async {},
        tidyTravelDocuments: (_) async {});

    test('hands the group to the co-manager, and no trip is lost', () async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim'], coManager: true);
      await deletion().removeData(me);
      expect((await theGroup()).isOwnedBy(maya), isTrue);
      expect((await trip('t_kim')).members, {maya: MemberRole.owner});
      expect((await trip()).members, {maya: MemberRole.owner});
    });

    test('without a co-manager, gives trips to travelers who joined', () async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim']);
      await joinLeo();
      await deletion().removeData(me);
      expect((await trip()).members, {leo: MemberRole.owner});
      expect(await repo.getTripById('t_kim'), isNull);
    });

    test('of a co-manager leaves the trips alone', () async {
      await seedCoordinated(repo, coManager: true);
      await deletion().removeData(maya);
      expect((await trip()).members, {me: MemberRole.owner});
      expect((await theGroup()).isCoordinator(maya), isFalse);
    });
  });

  test('who may do what', () async {
    await seedCoordinated(repo, coManager: true);
    await joinLeo();
    final g = await theGroup();
    final t = await trip();
    const all = {...GroupAction.values};
    const shared = {
      GroupAction.seeLogistics,
      GroupAction.addTravelers,
      GroupAction.manageCoordinatorPlans,
    };
    final inGroup = {me: all, maya: shared, leo: <GroupAction>{}, 'x': <GroupAction>{}, '': <GroupAction>{}};
    for (final MapEntry(key: who, value: may) in inGroup.entries) {
      expect({for (final a in GroupAction.values) if (g.can(who, a)) a}, may, reason: who);
    }
    final onTrip = {
      me: {...TripAction.values}..remove(TripAction.allowCoordination),
      maya: {
        TripAction.editPlans,
        TripAction.invite,
        TripAction.removeTraveler,
        TripAction.takeOutOfGroup,
      },
      leo: {TripAction.editPlans},
      'x': <TripAction>{},
      '': <TripAction>{},
    };
    for (final MapEntry(key: who, value: may) in onTrip.entries) {
      expect({for (final a in TripAction.values) if (t.can(who, a)) a}, may, reason: who);
    }
  });
}


