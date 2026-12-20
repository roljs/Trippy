import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';

void main() {
  group('DayPlannerView Group Collaboration (Task 3.2)', () {
    testWidgets('Shows expanded Group Day badge & Group Item card and peer Combine overlay', (tester) async {
      final repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);

      final tripA = Trip(
        id: 'trip_a',
        title: 'Japan - You',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 4),
        endDate: DateTime(2026, 10, 6),
        ownerId: 'user_current',
        inviteCode: 'AAA-101',
        members: const {'user_current': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      final tripB = Trip(
        id: 'trip_b',
        title: 'Japan - Maya',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 2),
        endDate: DateTime(2026, 10, 7),
        ownerId: 'uid_maya',
        inviteCode: 'BBB-202',
        members: const {'uid_maya': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(tripA);
      await repo.createTrip(tripB);

      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_jp',
          title: 'Japan Friends',
          destination: 'Tokyo',
          startDate: DateTime(2026, 10, 2),
          endDate: DateTime(2026, 10, 7),
          inviteCode: 'GRP-1000',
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
        inviteCode: 'GRP-1000',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );

      // Group Welcome Dinner on Oct 2 (expanded Group Day outside Party A's Oct 4-6!)
      final welcomeDinner = Activity(
        id: 'act_welcome',
        tripId: tripB.id,
        date: DateTime(2026, 10, 2),
        startTime: '10:00',
        endTime: '12:00',
        title: 'Group Welcome Brunch',
      );
      await repo.addActivity(welcomeDinner);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_jp',
        activity: welcomeDinner,
        ownerPartyName: 'Maya',
      );

      // Overlapping peer activity on Oct 4
      await repo.addActivity(Activity(
        id: 'act_own',
        tripId: tripA.id,
        date: DateTime(2026, 10, 4),
        startTime: '10:00',
        endTime: '11:30',
        title: 'My Shibuya Walk',
        isVisibleToGroup: true,
      ));
      await repo.addActivity(Activity(
        id: 'act_maya',
        tripId: tripB.id,
        date: DateTime(2026, 10, 4),
        startTime: '10:00',
        endTime: '11:30',
        title: 'Maya Coffee Tasting',
        isVisibleToGroup: true,
      ));

      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: Consumer(
            builder: (ctx, ref, _) {
              container = ProviderScope.containerOf(ctx);
              return const MaterialApp(home: Scaffold(body: DayPlannerView()));
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      container.read(focusedTripDateProvider.notifier).setDate(DateTime(2026, 10, 2));
      await tester.pumpAndSettle();

      // Oct 2 should display expanded Group Day badge, banner, and the Group Brunch
      expect(find.byKey(const ValueKey('day_planner_group_day_badge')), findsOneWidget);
      expect(find.byKey(const ValueKey('day_planner_group_day_banner')), findsOneWidget);
      expect(find.text('Group Welcome Brunch'), findsOneWidget);
      expect(find.byKey(const ValueKey('day_planner_party_badge_act_welcome')), findsOneWidget);
      // Owned by Maya -> not draggable/resizable by You
      expect(find.byKey(const ValueKey('activity_drag_handle_act_welcome')), findsNothing);

      // Switch to Oct 4 + Combine All -> both overlapping activities appear!
      container.read(participantLensProvider.notifier).selectAll([tripA.id, tripB.id]);
      container.read(focusedTripDateProvider.notifier).setDate(DateTime(2026, 10, 4));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('day_planner_group_day_badge')), findsNothing);
      expect(find.text('My Shibuya Walk'), findsOneWidget);
      expect(find.text('Maya Coffee Tasting'), findsOneWidget);
      expect(find.byKey(const ValueKey('day_planner_party_badge_act_maya')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity_drag_handle_act_own')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity_drag_handle_act_maya')), findsNothing);
    });
  });
}
