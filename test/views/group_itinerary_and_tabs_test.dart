import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/attractions/attractions_view.dart';
import 'package:trippy/views/flights/flights_view.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import 'package:trippy/views/stays/stays_view.dart';

void main() {
  group('Group Itinerary, Flights, Stays, and Activities Views (Task 3.3)', () {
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
        endDate: DateTime(2026, 10, 6),
        ownerId: 'user_current',
        inviteCode: 'AAA-101',
        members: const {'user_current': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      tripB = Trip(
        id: 'trip_b',
        title: 'Japan - Maya',
        destination: 'Tokyo',
        startDate: DateTime(2026, 10, 3),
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
          startDate: DateTime(2026, 10, 3),
          endDate: DateTime(2026, 10, 7),
          inviteCode: 'GRP-3333',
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
        inviteCode: 'GRP-3333',
        partyTrip: tripB,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );

      // Shared Group Stay on Oct 3-5 (expands Party A's start date to Oct 3!)
      final airbnb = Stay(
        id: 'stay_airbnb',
        tripId: tripB.id,
        type: StayType.rental,
        name: 'Shibuya Group House',
        checkInDate: DateTime(2026, 10, 3),
        checkOutDate: DateTime(2026, 10, 5),
      );
      await repo.addStay(airbnb);
      await repo.upgradeStayToGroup(
        groupId: 'grp_jp',
        stay: airbnb,
        ownerPartyName: 'Maya',
      );

      // Maya personal visible flight
      await repo.addFlight(Flight(
        id: 'flt_maya',
        tripId: tripB.id,
        airline: 'JAL',
        flightNumber: 'JL067',
        departureAirport: 'SEA',
        arrivalAirport: 'NRT',
        departureTime: DateTime(2026, 10, 3, 12, 0),
        arrivalTime: DateTime(2026, 10, 4, 14, 0),
        isVisibleToGroup: true,
      ));

      // Maya personal visible activity
      await repo.addActivity(Activity(
        id: 'act_maya',
        tripId: tripB.id,
        date: DateTime(2026, 10, 4),
        startTime: '15:00',
        title: 'Maya Ramen Tour',
        isVisibleToGroup: true,
      ));
    });

    testWidgets('Logistics Full View shows expanded Group Day badge & StaysView shows Group Stay badge', (tester) async {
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
              return const MaterialApp(home: Scaffold(body: LogisticsView()));
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      await tester.pumpAndSettle();

      // Oct 3 is expanded by the Group Stay -> should display GROUP day badge!
      expect(find.byKey(const ValueKey('itinerary_group_day_badge_2026-10-03')), findsOneWidget);
      expect(find.text('Shibuya Group House'), findsWidgets);
    });

    testWidgets('Combined Flights, Stays, and Activities views display peer attribution badges', (tester) async {
      tester.view.physicalSize = const Size(1000, 800);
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
              return const MaterialApp(
                home: DefaultTabController(
                  length: 3,
                  child: Scaffold(
                    body: TabBarView(
                      children: [
                        FlightsView(),
                        StaysView(),
                        AttractionsView(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      container.read(participantLensProvider.notifier).selectAll([tripA.id, tripB.id]);
      await tester.pumpAndSettle();

      // Flights tab shows Maya's flight with party badge
      expect(find.text('JL067'), findsOneWidget);
      expect(find.byKey(const ValueKey('flight_party_badge_flt_maya')), findsOneWidget);

      // Switch to StaysView
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: Consumer(
            builder: (ctx, ref, _) {
              container = ProviderScope.containerOf(ctx);
              return const MaterialApp(home: Scaffold(body: StaysView()));
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      container.read(participantLensProvider.notifier).selectAll([tripA.id, tripB.id]);
      await tester.pumpAndSettle();
      expect(find.text('Shibuya Group House'), findsOneWidget);
      expect(find.byKey(const ValueKey('stay_party_badge_stay_airbnb')), findsOneWidget);

      // Switch to AttractionsView
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: Consumer(
            builder: (ctx, ref, _) {
              container = ProviderScope.containerOf(ctx);
              return const MaterialApp(home: Scaffold(body: AttractionsView()));
            },
          ),
        ),
      );
      container.read(activeTripIdProvider.notifier).selectTrip(tripA.id);
      container.read(participantLensProvider.notifier).selectAll([tripA.id, tripB.id]);
      await tester.pumpAndSettle();
      expect(find.text('Maya Ramen Tour'), findsOneWidget);
      expect(find.byKey(const ValueKey('activity_list_party_badge_act_maya')), findsOneWidget);
    });
  });
}
