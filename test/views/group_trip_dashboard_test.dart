import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';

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
      expect(find.text('Create Group Trip'), findsOneWidget);
      expect(find.text('Join Group Trip'), findsOneWidget);

      await tester.tap(find.text('Create Group Trip'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('create_group_party_name_field')),
        'Alex & Sam',
      );
      await tester.tap(find.byKey(const ValueKey('create_group_submit_button')));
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

      // Open Group Settings from the trip card badge
      await tester.tap(find.byKey(const ValueKey('trip_group_badge_trip_japan_2026')));
      await tester.pumpAndSettle();

      expect(find.text('Tokyo Squad 2026'), findsOneWidget);
      expect(find.text('GRP-7777'), findsOneWidget);

      // Attempt to Leave Group -> should show blocking owned items panel!
      await tester.tap(find.byKey(const ValueKey('leave_group_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('leave_group_blocking_panel')), findsOneWidget);

      // Downgrade the owned item -> blocking panel clears!
      await tester.tap(find.text('Downgrade'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('leave_group_blocking_panel')), findsNothing);
    });
  });
}
