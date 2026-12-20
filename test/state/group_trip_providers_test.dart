import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/trip_providers.dart';

/// Like the security rules: a group can only be read by its members.
class _MembersOnlyRepository extends MockTripRepository {
  final memberships = StreamController<List<TripGroup>>.broadcast();
  bool isMember = false;

  @override
  Stream<List<TripGroup>> watchGroupsForUser(String userId) =>
      memberships.stream;

  @override
  Stream<TripGroup?> watchTripGroup(String groupId) =>
      isMember ? super.watchTripGroup(groupId) : Stream.value(null);
}

void main() {
  group('Group Trip Riverpod Providers & Participant Lens', () {
    late MockTripRepository repo;
    late Trip tripA;
    late Trip tripB;

    setUp(() async {
      repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);
      tripA = Trip(
        id: 'trip_a',
        title: 'Japan - You',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 4),
        endDate: DateTime(2026, 10, 8),
        ownerId: 'user_current',
        inviteCode: 'AAA-100',
        members: const {'user_current': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      tripB = Trip(
        id: 'trip_b',
        title: 'Japan - Maya',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 2),
        endDate: DateTime(2026, 10, 10),
        ownerId: 'uid_maya',
        inviteCode: 'BBB-200',
        members: const {'uid_maya': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(tripA);
      await repo.createTrip(tripB);

      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_jp',
          title: 'Japan 2026',
          destination: 'Tokyo',
          startDate: DateTime(2026, 10, 1),
          endDate: DateTime(2026, 10, 12),
          inviteCode: 'GRP-JP26',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: tripA,
        partyDisplayName: 'You',
        partyColorHex: '#0D9488',
      );
      await repo.joinTripGroup(
        inviteCode: 'GRP-JP26',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );

      // Personal items
      await repo.addActivity(Activity(
        id: 'a_own',
        tripId: tripA.id,
        date: DateTime(2026, 10, 5),
        startTime: '10:00',
        title: 'My Museum',
        isVisibleToGroup: true,
      ));
      await repo.addActivity(Activity(
        id: 'b_pub',
        tripId: tripB.id,
        date: DateTime(2026, 10, 5),
        startTime: '11:00',
        title: 'Maya Coffee',
        isVisibleToGroup: true,
      ));
      await repo.addActivity(Activity(
        id: 'b_priv',
        tripId: tripB.id,
        date: DateTime(2026, 10, 5),
        startTime: '13:00',
        title: 'Maya Private Errand',
        isVisibleToGroup: false,
      ));

      // Group Activity on Oct 2 (OUTSIDE Party A's Oct 4-8 range!)
      final welcomeDinner = Activity(
        id: 'grp_dinner',
        tripId: tripB.id,
        date: DateTime(2026, 10, 2),
        startTime: '19:00',
        title: 'Welcome Dinner',
      );
      await repo.addActivity(welcomeDinner);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_jp',
        activity: welcomeDinner,
        ownerPartyName: 'Maya',
      );
    });

    Future<void> pumpStreams() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }

    test('Solo mode merges own items + Group Items and expands Group Days', () async {
      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue('user_current'),
        ],
      );
      addTearDown(container.dispose);

      // Subscribe to keep streams active
      container.listen(userTripsProvider, (_, _) {});
      container.listen(activeGroupProvider, (_, _) {});
      container.listen(activeTripActivitiesProvider, (_, _) {});
      container.listen(activeTripStaysProvider, (_, _) {});
      container.listen(activeTripFlightsProvider, (_, _) {});
      container.listen(groupActivitiesProvider('grp_jp'), (_, _) {});
      container.listen(groupStaysProvider('grp_jp'), (_, _) {});
      container.listen(groupFlightsProvider('grp_jp'), (_, _) {});

      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await pumpStreams();

      final scoped = container.read(lensScopedActivitiesProvider);
      expect(scoped.map((s) => s.item.id), containsAll(['a_own', 'grp_dinner']));
      expect(scoped.map((s) => s.item.id), isNot(contains('b_pub')));
      expect(scoped.map((s) => s.item.id), isNot(contains('b_priv')));

      final dinner = scoped.firstWhere((s) => s.item.id == 'grp_dinner');
      expect(dinner.isGroupItem, isTrue);
      expect(dinner.isEditable, isFalse); // Owned by Maya

      // Date window should expand to Oct 2 and mark Oct 2 & Oct 3 as expanded Group Days
      final window = container.read(lensEffectiveDateWindowProvider)!;
      expect(window.startDate, DateTime(2026, 10, 2));
      expect(window.endDate, DateTime(2026, 10, 8));
      expect(window.isExpandedGroupDate(DateTime(2026, 10, 2)), isTrue);
      expect(window.isExpandedGroupDate(DateTime(2026, 10, 3)), isTrue);
      expect(window.isExpandedGroupDate(DateTime(2026, 10, 4)), isFalse);
    });

    test('Peek hides peer private items; Combine deduplicates Group Items', () async {
      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue('user_current'),
        ],
      );
      addTearDown(container.dispose);

      container.listen(userTripsProvider, (_, _) {});
      container.listen(activeGroupProvider, (_, _) {});
      container.listen(activeTripActivitiesProvider, (_, _) {});
      container.listen(peerVisibleActivitiesProvider(tripB.id), (_, _) {});
      container.listen(peerTripProvider(tripB.id), (_, _) {});
      container.listen(groupActivitiesProvider('grp_jp'), (_, _) {});

      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await pumpStreams();

      // Peek Maya
      container.read(participantLensProvider.notifier).peekParty(tripB.id, ownTripId: tripA.id);
      await pumpStreams();

      final peekActs = container.read(lensScopedActivitiesProvider);
      expect(peekActs.map((s) => s.item.id), containsAll(['b_pub', 'grp_dinner']));
      expect(peekActs.map((s) => s.item.id), isNot(contains('b_priv')));
      expect(peekActs.map((s) => s.item.id), isNot(contains('a_own')));

      // Combine All (You + Maya)
      container.read(participantLensProvider.notifier).selectAll([tripA.id, tripB.id]);
      await pumpStreams();

      final combinedActs = container.read(lensScopedActivitiesProvider);
      expect(combinedActs.map((s) => s.item.id), containsAll(['a_own', 'b_pub', 'grp_dinner']));
      expect(combinedActs.map((s) => s.item.id), isNot(contains('b_priv')));
      // Group item appears EXACTLY ONCE
      expect(combinedActs.where((s) => s.item.id == 'grp_dinner').length, 1);

      // Combined date window covers union (Oct 2..Oct 10)
      final window = container.read(lensEffectiveDateWindowProvider)!;
      expect(window.startDate, DateTime(2026, 10, 2));
      expect(window.endDate, DateTime(2026, 10, 10));
    });

    test('lists empty owned groups, and a dissolved group hides the lens', () async {
      final now = DateTime(2026, 10, 1);
      final base = (await repo.getTripGroup('grp_jp'))!;
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_empty',
          title: 'Empty',
          destination: 'Rome',
          startDate: DateTime(2026, 9, 1),
          endDate: DateTime(2026, 9, 2),
          inviteCode: 'GRP-EMPT',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
      );
      // Owned by someone else, so the dissolved group outlives the deletion.
      await repo.transferGroupOwnership(base.id, 'uid_maya');

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue('user_current'),
        ],
      );
      addTearDown(container.dispose);
      container.read(activeTripIdProvider.notifier).selectTrip('trip_a');
      container.listen(userGroupTripsProvider, (_, _) {});
      container.listen(lensScopedActivitiesProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));

      List<String> listed() => container
          .read(userGroupTripsProvider)
          .value!
          .map((g) => g.id)
          .toList();
      expect(listed(), ['grp_empty', 'grp_jp']);
      expect(container.read(activeGroupProvider).value?.id, 'grp_jp');
      expect(container.read(tripShowsGroupProvider('grp_jp')), isTrue);

      await repo.deleteOrDissolveTripGroup('grp_jp');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((await repo.getTripById('trip_a'))!.isInGroup, isTrue);
      expect(listed(), ['grp_empty']);
      expect(container.read(activeGroupProvider).value, isNull);
      expect(container.read(activeGroupStaysProvider), isEmpty);
      expect(container.read(tripShowsGroupProvider('grp_jp')), isFalse);
    });

    test('shows the active group as soon as the user becomes a member', () async {
      final limited = _MembersOnlyRepository();
      addTearDown(limited.memberships.close);
      await limited.createTrip(tripA);
      final group = await limited.createTripGroup(
        group: (await repo.getTripGroup('grp_jp'))!,
        initialPartyTrip: tripA,
      );
      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(limited),
          currentUserIdProvider.overrideWithValue('user_current'),
        ],
      );
      addTearDown(container.dispose);
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      container.listen(activeGroupProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      limited.memberships.add(const []);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(activeGroupProvider).value, isNull);

      limited.isMember = true;
      limited.memberships.add([group]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(activeGroupProvider).value?.id, group.id);
    });
  });
}
