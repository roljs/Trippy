import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import '../helpers/day.dart';

void main() {
  group('Meal Tagging & Day Planner Suggestions Tests', () {
    late Trip plannerTrip;
    late Stay hotelStay;

    setUp(() {
      final now = DateTime(2026, 6, 1);
      plannerTrip = Trip(
        id: 'meal_test_trip',
        title: 'Meal Test Trip',
        destination: 'Bangkok, Thailand',
        startDate: now,
        endDate: now.add(const Duration(days: 3)), // 4 days: June 1 - 4
        startLocation: 'Bangkok Suvarnabhumi (BKK)',
        endLocation: 'Bangkok Suvarnabhumi (BKK)',
        ownerId: 'user_test',
        inviteCode: 'MEAL-01',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_test': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      hotelStay = Stay(
        id: 'stay_hotel',
        tripId: plannerTrip.id,
        type: StayType.hotel,
        name: 'The Peninsula Bangkok',
        address: 'Charoen Nakhon Rd, Bangkok',
        checkInDate: DateTime(2026, 6, 1),
        checkOutDate: DateTime(2026, 6, 4),
      );
    });

    test('Activity serialization and deserialization with mealType', () {
      final activity = Activity(
        id: 'act_1',
        tripId: 'trip_1',
        date: DateTime(2026, 6, 1),
        startTime: '19:30',
        endTime: '21:00',
        title: 'Jay Fai Street Food',
        category: ActivityCategory.dining,
        mealType: 'dinner',
      );

      final map = activity.toMap();
      expect(map['mealType'], 'dinner');

      final restored = Activity.fromMap(map);
      expect(restored.mealType, 'dinner');

      // Legacy map without mealType
      final legacyMap = Map<String, dynamic>.from(map)..remove('mealType');
      final legacyRestored = Activity.fromMap(legacyMap);
      expect(legacyRestored.mealType, isNull);
    });

    testWidgets('Dinner dining activity does not falsely satisfy Breakfast suggestion',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // Activity is Dining at 20:00 (Dinner time), NOT breakfast
      final dinnerActivity = Activity(
        id: 'act_dinner',
        tripId: plannerTrip.id,
        date: DateTime(2026, 6, 1),
        startTime: '20:00',
        endTime: '21:30',
        title: 'Street Food Tour',
        category: ActivityCategory.dining,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(plannerTrip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([hotelStay])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([dinnerActivity])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Previously, any dining activity caused hasBreakfast to be true.
      // Now, Missing Breakfast MUST be suggested!
      expect(keyed('suggestion_breakfast'), findsOneWidget);
      // Missing Lunch should also be suggested
      expect(keyed('suggestion_lunch'), findsOneWidget);
      // Dinner is satisfied (by 20:00 dining activity)
      expect(keyed('suggestion_dinner'), findsNothing);
    });

    testWidgets('Activity tagged with mealType: breakfast satisfies Breakfast and leaves Dinner suggested',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final taggedBreakfast = Activity(
        id: 'act_breakfast',
        tripId: plannerTrip.id,
        date: DateTime(2026, 6, 1),
        startTime: '08:00',
        title: 'Morning Market Snacks',
        category: ActivityCategory.custom,
        mealType: 'breakfast',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(plannerTrip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([hotelStay])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([taggedBreakfast])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Breakfast is fulfilled by tagged meal
      expect(keyed('suggestion_breakfast'), findsNothing);
      // Lunch and Dinner are still missing
      expect(keyed('suggestion_lunch'), findsOneWidget);
      expect(keyed('suggestion_dinner'), findsOneWidget);

      // The timeline says which meal it is
      expect(find.textContaining('· Breakfast'), findsWidgets);
    });

    testWidgets('Activity tagged with mealType: dinner satisfies Dinner and leaves Breakfast suggested',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final taggedDinner = Activity(
        id: 'act_dinner',
        tripId: plannerTrip.id,
        date: DateTime(2026, 6, 1),
        startTime: '19:00',
        title: 'Riverside Feast',
        category: ActivityCategory.attraction,
        mealType: 'dinner',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(plannerTrip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([hotelStay])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([taggedDinner])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(keyed('suggestion_breakfast'), findsOneWidget);
      expect(keyed('suggestion_lunch'), findsOneWidget);
      expect(keyed('suggestion_dinner'), findsNothing);
      expect(find.textContaining('· Dinner'), findsWidgets);
    });
  });

  group('Logistics View Overnight Flight Single-Row Track Allocation Tests', () {
    testWidgets('Overnight flight on Day 1 is placed in track 0 alongside subsequent hotel stay',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 6, 1);
      final trip = Trip(
        id: 'flight_row_trip',
        title: 'Flight Row Test Trip',
        destination: 'Bangkok, Thailand',
        startDate: now,
        endDate: now.add(const Duration(days: 6)), // 7 days: June 1 - 7
        startLocation: 'San Francisco (SFO)',
        endLocation: 'San Francisco (SFO)',
        ownerId: 'user_test',
        inviteCode: 'ROW-01',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_test': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      // Overnight flight on Day 1: departs June 1 at 23:00, arrives June 2 at 06:00
      final overnightFlight = Flight(
        id: 'flt_overnight_d1',
        tripId: trip.id,
        airline: 'EVA Air',
        flightNumber: 'BR027',
        departureAirport: 'SFO',
        arrivalAirport: 'BKK',
        departureTime: DateTime(2026, 6, 1, 23, 0),
        arrivalTime: DateTime(2026, 6, 2, 6, 0),
        isOvernight: true,
      );

      // Hotel stay starts on Day 2: check-in June 2, check-out June 6
      final hotelStay = Stay(
        id: 'stay_hotel_d2',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'The Peninsula Bangkok',
        address: 'Bangkok',
        checkInDate: DateTime(2026, 6, 2),
        checkOutDate: DateTime(2026, 6, 6),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([overnightFlight])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([hotelStay])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: LogisticsView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both are in the first row, one after the other
      final flight = tester.getRect(keyed('board_flight_flt_overnight_d1'));
      final hotel = tester.getRect(keyed('board_stay_stay_hotel_d2'));
      expect(flight.top, hotel.top);
      expect(flight.right, lessThanOrEqualTo(hotel.left));
    });
  });
}
