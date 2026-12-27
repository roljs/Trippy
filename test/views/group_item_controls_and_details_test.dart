import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/add_flight_sheet.dart';
import 'package:trippy/views/common/group_party_details_section.dart';
import '../helpers/group_trip_fixtures.dart';

void main() {
  group('Group Item Controls & Shareable Personal Details (Tasks 4.1 & 4.2)', () {
    late MockTripRepository repo;
    late Trip tripA;
    late Trip tripB;

    setUp(() async {
      repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);
      tripA = Trip(
        id: 'trip_a',
        title: 'Japan - Alex & Sam',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 6),
        ownerId: 'user_current',
        inviteCode: 'AAA-111',
        members: const {'user_current': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      tripB = Trip(
        id: 'trip_b',
        title: 'Japan - Maya',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 6),
        ownerId: 'uid_maya',
        inviteCode: 'BBB-222',
        members: const {'uid_maya': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(tripA);
      await repo.createTrip(tripB);
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_jp',
          title: 'Japan Group',
          destination: 'Tokyo',
          startDate: DateTime(2026, 10, 1),
          endDate: DateTime(2026, 10, 6),
          inviteCode: 'GRP-4444',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: tripA,
        partyDisplayName: 'Alex & Sam',
        partyColorHex: '#0D9488',
      );
      await repo.joinTripGroup(
        inviteCode: 'GRP-4444',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );
    });

    testWidgets('Personal activity sheet shows visibility toggle & sharing with the group', (tester) async {
      final act = Activity(
        id: 'act_1',
        tripId: tripA.id,
        date: DateTime(2026, 10, 2),
        startTime: '18:00',
        title: 'Izakaya Dinner',
        isVisibleToGroup: true,
      );
      await repo.addActivity(act);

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
              return MaterialApp(
                home: Scaffold(body: AddActivitySheet(activityToEdit: act)),
              );
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('upgrade_to_group_button')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('item_group_visibility_toggle')), findsOneWidget);
      expect(find.byKey(const ValueKey('upgrade_to_group_button')), findsOneWidget);

      // Tap Upgrade -> confirm dialog -> moves activity to Group Activities
      await tester.tap(find.byKey(const ValueKey('upgrade_to_group_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      final groupActs = await repo.getGroupActivities('grp_jp');
      expect(groupActs.length, 1);
      expect(groupActs.first.id, 'act_1');
      expect(groupActs.first.ownerTripId, tripA.id);
    });

    testWidgets('Non-owner Group Flight sheet shows Opt-Out, Quick Add Transfer, and hides Save/Delete', (tester) async {
      final flight = Flight(
        id: 'flt_grp',
        tripId: tripB.id,
        airline: 'ANA',
        flightNumber: 'NH203',
        departureAirport: 'SEA',
        arrivalAirport: 'HND',
        departureTime: DateTime(2026, 10, 1, 12, 0),
        arrivalTime: DateTime(2026, 10, 2, 14, 0),
      );
      await repo.addFlight(flight);
      final promoted = await repo.upgradeFlightToGroup(
        groupId: 'grp_jp',
        flight: flight,
        ownerPartyName: 'Maya',
      );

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
              return MaterialApp(
                home: Scaffold(body: AddFlightSheet(flightToEdit: promoted)),
              );
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('group_item_participation_toggle')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('group_item_participation_toggle')), findsOneWidget);
      expect(find.byKey(const ValueKey('group_quick_add_linked_flight')), findsOneWidget);
      expect(find.byKey(const ValueKey('save_item')), findsNothing);
    });

    testWidgets('GroupPartyDetailsSection supports Private/Shared toggle and clickable peer shared chips', (tester) async {
      final now = DateTime(2026, 10, 1);
      await repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: tripB.id,
        partyDisplayName: 'Maya',
        groupId: 'grp_jp',
        itemType: GroupItemType.flight,
        itemId: 'flt_grp',
        isSharedWithGroup: true,
        seat: '22C',
        confirmationRef: 'MAYA99',
        attachments: const ['Maya_Flight.pdf|https://example.com/maya.pdf'],
        updatedAt: now,
      ));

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
              return const MaterialApp(
                home: Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: GroupPartyDetailsSection(
                      groupId: 'grp_jp',
                      itemType: GroupItemType.flight,
                      itemId: 'flt_grp',
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await tester.pumpAndSettle();

      // Initially collapsed (pay-as-you-go!) + Maya's shared chip visible
      expect(find.byKey(const ValueKey('add_my_personal_details_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('peer_shared_details_chip_trip_b')), findsOneWidget);

      // Tap Maya's chip -> opens read-only peer shared details dialog
      await tester.tap(find.byKey(const ValueKey('peer_shared_details_chip_trip_b')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('peer_shared_details_dialog_trip_b')), findsOneWidget);
      expect(find.text('22C'), findsOneWidget);
      expect(find.text('MAYA99'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Expand My Personal Details, enter seat, toggle Shared with Group, and save!
      await tester.tap(find.byKey(const ValueKey('add_my_personal_details_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Only your party can see this'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('personal_details_seat_field')),
        '14A',
      );
      await tapKey(tester, 'my_personal_details_share_toggle');
      await tester.pumpAndSettle();
      expect(find.text('The others see these details'), findsOneWidget);

      await tapKey(tester, 'save_my_personal_details_btn');
      await tester.pumpAndSettle();

      final saved = await repo.getAccessibleGroupPartyDetails(
        groupId: 'grp_jp',
        itemType: GroupItemType.flight,
        itemId: 'flt_grp',
        myPartyTripId: tripA.id,
      );
      final mine = saved.firstWhere((d) => d.partyTripId == tripA.id);
      expect(mine.seat, '14A');
      expect(mine.isSharedWithGroup, isTrue);
    });
  });
}
