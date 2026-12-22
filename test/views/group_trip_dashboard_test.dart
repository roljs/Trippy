import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/dashboard/group_trip_dialogs.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  group('Group Trip Dashboard Dialogs (Task 2.2)', () {
    testWidgets('Create Group Trip from 3-dots menu on mobile viewport', (tester) async {
      final repo = MockTripRepository();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: const MaterialApp(home: TripDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Open 3-dots menu and select Create Group Trip
      await tester.tap(find.byKey(const ValueKey('dashboard_more_menu')));
      await tester.pumpAndSettle();
      expect(find.text('New group trip'), findsOneWidget);
      expect(find.text('Join with a code'), findsOneWidget);

      await tester.tap(find.text('New group trip'));
      await tester.pumpAndSettle();

      // Linking is optional; choosing a trip fills in the group's details
      await tapKey(tester, 'create_group_trip_dropdown');
      await tester.tap(find.text('Japan Odyssey: Tokyo & Kyoto').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create_group_party_name_field')),
        'Alex & Sam',
      );
      await tapKey(tester, 'create_group_submit_button');

      // Lands on the new group's page
      expect(find.text('Alex & Sam'), findsOneWidget);
      expect(find.textContaining('Your party'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Linked trip card should now display the Group badge
      expect(find.byKey(const ValueKey('trip_group_badge_trip_japan_2026')), findsOneWidget);
      expect(find.text('Alex & Sam'), findsOneWidget);
    });

    testWidgets('Join Group Trip preview & Leave Group ownership guard on desktop', (tester) async {
      final repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);
      final hostTrip = (await repo.getTripById('trip_japan_2026'))!;
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_test',
          title: 'Tokyo Squad 2026',
          destination: 'Tokyo',
          startDate: hostTrip.startDate,
          endDate: hostTrip.endDate,
          inviteCode: 'GRP-7777',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: hostTrip,
        partyDisplayName: 'Alex & Sam',
        partyColorHex: '#0D9488',
      );
      // Upgrade an activity so Leave Group triggers the ownership guard
      final act = (await repo.getActivities(hostTrip.id)).first;
      await repo.upgradeActivityToGroup(
        groupId: 'grp_test',
        activity: act,
        ownerPartyName: 'Alex & Sam',
      );

      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: const MaterialApp(home: TripDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Open Group Settings from the trip card
      await tapKey(tester, 'trip_card_actions_trip_japan_2026');
      await tester.tap(find.text('Group settings'));
      await tester.pumpAndSettle();

      expect(find.text('Tokyo Squad 2026'), findsOneWidget);
      expect(find.text('GRP-7777'), findsOneWidget);

      // Leaving says what happens to the plan that others see
      await tapKey(tester, 'unlink_trip_trip_japan_2026');
      expect(find.byKey(const ValueKey('leave_group_blocking_panel')), findsOneWidget);

      expect(find.text(act.title), findsOneWidget);
      expect(find.text('It goes back to your own trip.'), findsOneWidget);

      await tapKey(tester, 'unlink_trip_confirm_button');
      expect((await repo.getTripById(hostTrip.id))!.isInGroup, isFalse);
      final mine = (await repo.getActivities(hostTrip.id))
          .where((a) => a.title == act.title);
      expect(mine.single.isGroupItem, isFalse);
    });

    Future<void> pickDate(WidgetTester tester, String key, String day) async {
      await tapKey(tester, key);
      await tester.tap(find.text(day).last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    for (final (name, size) in [('mobile', mobile), ('desktop', desktop)]) {
      testWidgets('creates a standalone group after validating dates on $name',
          (tester) async {
        final repo = UserScopedTripRepository();
        await pumpGroupApp(
          tester,
          repo: repo,
          home: const TripDashboardScreen(),
          size: size,
        );
        await tester.tap(find.text('Group Trips'));
        await tester.pumpAndSettle();
        await tapKey(tester, 'group_tab_create_button');

        await tapKey(tester, 'create_group_submit_button');
        expect(find.text('Enter a group name'), findsOneWidget);
        expect(find.text('Choose start and end dates'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('create_group_title_field')),
          'Lisbon 2027',
        );
        await tester.enterText(
          find.byKey(const ValueKey('create_group_dest_field')),
          'Lisbon',
        );
        await pickDate(tester, 'group_start_date_field', '15');
        await pickDate(tester, 'group_end_date_field', '10');
        await tapKey(tester, 'create_group_submit_button');
        expect(
          find.text('The end date must be on or after the start date'),
          findsOneWidget,
        );

        await pickDate(tester, 'group_end_date_field', '20');
        await tapKey(tester, 'create_group_submit_button');
        expect(find.text('No trips are linked yet.'), findsOneWidget);
        final created = (await repo.watchGroupsForUser(me).first).single;
        expect(created.title, 'Lisbon 2027');
        expect(created.startDate.day, 15);
        expect(created.endDate.day, 20);
        expect(created.partyTrips, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('joining with the code of a deleted group says so', (tester) async {
      final repo = UserScopedTripRepository();
      await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
      await repo.deleteOrDissolveTripGroup('g');
      await pumpGroupApp(
        tester,
        repo: repo,
        home: const Scaffold(
          body: JoinGroupTripDialog(initialInviteCode: 'GRP-G'),
        ),
      );
      expect(find.textContaining('may have been deleted'), findsOneWidget);
    });
  });
}
