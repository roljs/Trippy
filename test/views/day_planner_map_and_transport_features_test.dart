import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/trip_map_helper.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/day_planner/widgets/day_planner_map_panel.dart';
import 'package:trippy/views/flights/flights_view.dart';
import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart' show tapKey;

void main() {
  group('Req 1: Flight Duration Visual Centering', () {
    testWidgets('the duration is centered between departure and arrival',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final flight = Flight(
        id: 'flight_test_1',
        tripId: 'trip_1',
        airline: 'Thai Airways',
        flightNumber: 'TG600',
        departureAirport: 'BKK',
        arrivalAirport: 'HND',
        departureTime: DateTime(2026, 6, 1, 8, 0),
        arrivalTime: DateTime(2026, 6, 1, 16, 30),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          activeTripFlightsProvider
              .overrideWith((ref) => Stream.value([flight])),
        ],
        child: const MaterialApp(home: Scaffold(body: FlightsView())),
      ));
      await tester.pumpAndSettle();

      final from = tester.getCenter(find.text('BKK')).dx;
      final to = tester.getCenter(find.text('HND')).dx;
      // Two time zones apart: 8.5 hours by the clocks are 6.5 in the air
      final between = tester.getCenter(find.text('6h 30m')).dx;
      expect(between, greaterThan(from));
      expect(between, lessThan(to));
      expect((between - (from + to) / 2).abs(), lessThan(40));
    });
  });

  group('Req 2: Transport Activity Flight Transfer Toggle & Positioning', () {
    testWidgets('Toggle controls flight link visibility and is positioned between times and route locations',
        (WidgetTester tester) async {
      final now = DateTime(2026, 6, 1);
      final trip = Trip(
        id: 'trip_transport_test',
        title: 'Bangkok Adventure',
        destination: 'Bangkok',
        startDate: now,
        endDate: now.add(const Duration(days: 5)),
        ownerId: 'user_1',
        inviteCode: 'TRIP-X',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_1': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      final flight = Flight(
        id: 'flight_1',
        tripId: trip.id,
        airline: 'Singapore Airlines',
        flightNumber: 'SQ970',
        departureAirport: 'SIN',
        arrivalAirport: 'BKK',
        departureTime: now.add(const Duration(hours: 10)),
        arrivalTime: now.add(const Duration(hours: 12)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: now,
                initialCategory: ActivityCategory.transport,
                initialTitle: 'Airport Taxi',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Off, so the flight is not asked for
      expect(keyed('flight_transfer_switch'), findsOneWidget);
      expect(keyed('activity_flight_null'), findsNothing);
      expect(keyed('transfer_direction'), findsNothing);

      // It comes before the places that it fills in
      final from = keyed('transport_from_location_picker_button');
      expect(tester.getCenter(keyed('flight_transfer_switch')).dy,
          lessThan(tester.getCenter(from).dy));

      await tapKey(tester, 'flight_transfer_switch');
      expect(find.text('Flight'), findsOneWidget);
      await tester.tap(keyed('activity_flight_null'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('SQ970').last);
      await tester.pumpAndSettle();
      expect(find.text('To the airport'), findsOneWidget);
      expect(find.text('From the airport'), findsOneWidget);
    });
  });

  group('Req 4: Suggestions Panel Flags Transport Activities Missing To and/or From', () {
    late Trip trip;

    setUp(() {
      final now = DateTime(2026, 6, 1);
      trip = Trip(
        id: 'trip_sugg_test',
        title: 'Route Validation Trip',
        destination: 'Bangkok, Thailand',
        startDate: now,
        endDate: now.add(const Duration(days: 3)),
        startLocation: 'BKK',
        endLocation: 'BKK',
        ownerId: 'user_test',
        inviteCode: 'SUGG-01',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_test': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
    });

    testWidgets('Flags transport missing both From & To, missing From only, and missing To only',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final date = DateTime(2026, 6, 1);

      // 1. Missing both from & to
      final actMissingBoth = Activity(
        id: 'act_missing_both',
        tripId: trip.id,
        date: date,
        startTime: '10:00',
        endTime: '11:00',
        title: 'Morning Express Shuttle',
        category: ActivityCategory.transport,
      );

      // 2. Missing from only
      final actMissingFrom = Activity(
        id: 'act_missing_from',
        tripId: trip.id,
        date: date,
        startTime: '14:00',
        endTime: '15:00',
        title: 'Afternoon Bus',
        category: ActivityCategory.transport,
        toLocation: 'Grand Palace, Bangkok',
      );

      // 3. Missing to only
      final actMissingTo = Activity(
        id: 'act_missing_to',
        tripId: trip.id,
        date: date,
        startTime: '16:00',
        endTime: '17:00',
        title: 'Evening Ferry',
        category: ActivityCategory.transport,
        fromLocation: 'Sathorn Pier, Bangkok',
      );

      final stay = Stay(
        id: 'stay_1',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'The Peninsula Bangkok',
        address: 'Bangkok',
        checkInDate: date,
        checkOutDate: date.add(const Duration(days: 3)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
            activeTripActivitiesProvider.overrideWith(
                (ref) => Stream.value([actMissingBoth, actMissingFrom, actMissingTo])),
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

      // Verify that suggestions pane flags all 3 transport activities (searching with skipOffstage: false in scrollable list)
      expect(
        find.text('Morning Express Shuttle has no start and destination', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Afternoon Bus has no start', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Evening Ferry has no destination', skipOffstage: false),
        findsOneWidget,
      );
    });
  });

  group('Iteration #14: Itinerary Map View & Day Planner Improvements', () {
    test('Req 3: 3942 West Lake Sammish Pkwy SE, Bellevue WA resolves to Bellevue/Lake Sammamish, NOT Seattle Arboretum', () {
      final addr = '3942 West Lake Sammish Pkwy SE, Bellevue WA 98008, USA';
      final coords = TripMapHelper.resolveCoordinates(addr);

      // Bellevue / Lake Sammamish coordinates: (47.5747, -122.1093)
      expect(coords.lat, closeTo(47.5747, 0.05));
      expect(coords.lng, closeTo(-122.1093, 0.05));

      // Seattle Arboretum coordinates: (47.63, -122.29)
      final distToArboretumLat = (coords.lat - 47.63).abs();
      final distToArboretumLng = (coords.lng - (-122.29)).abs();
      expect(distToArboretumLat > 0.04 || distToArboretumLng > 0.1, isTrue);
    });

    testWidgets('Req 2: Day planner ignores activities without locations when rendering the map view',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final date = DateTime(2026, 6, 1);
      final trip = Trip(
        id: 'trip_no_loc_test',
        title: 'Location Test Trip',
        destination: 'Bangkok, Thailand',
        startDate: date,
        endDate: date.add(const Duration(days: 2)),
        startLocation: 'BKK',
        endLocation: 'BKK',
        ownerId: 'user_loc',
        inviteCode: 'LOC-01',
        members: const {'user_loc': MemberRole.owner},
        createdAt: date,
        updatedAt: date,
      );

      final actWithLoc = Activity(
        id: 'act_with_loc',
        tripId: trip.id,
        date: date,
        startTime: '09:00',
        title: 'Wat Pho Temple',
        location: 'Sanam Chai Rd, Bangkok',
        category: ActivityCategory.attraction,
      );

      final actNoLoc = Activity(
        id: 'act_no_loc',
        tripId: trip.id,
        date: date,
        startTime: '10:30',
        title: 'Review Packing List',
        location: null, // No location!
        category: ActivityCategory.custom,
      );

      final actEmptyLoc = Activity(
        id: 'act_empty_loc',
        tripId: trip.id,
        date: date,
        startTime: '11:00',
        title: 'Relax at hotel',
        location: '   ', // Empty whitespace location!
        category: ActivityCategory.custom,
      );

      final actTransport = Activity(
        id: 'act_transfer',
        tripId: trip.id,
        date: date,
        startTime: '14:00',
        title: 'Express Shuttle',
        fromLocation: 'Grand Palace, Bangkok',
        toLocation: 'Chao Phraya Pier, Bangkok',
        category: ActivityCategory.transport,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DayPlannerMapPanel(
              trip: trip,
              date: date,
              dayNumber: 1,
              dayActivities: [actWithLoc, actNoLoc, actEmptyLoc, actTransport],
              defaultCountry: 'Thailand',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only activities WITH locations should have pins
      // actWithLoc has 1 pin, actTransport has 2 pins (from and to) -> total 3 pins
      expect(find.textContaining('3 locations on map'), findsOneWidget);
      expect(find.text('All Pins (3)'), findsOneWidget);

      // Activities without locations should NOT have header filter chips
      expect(find.byKey(const ValueKey('map_chip_act_with_loc')), findsOneWidget);
      expect(find.byKey(const ValueKey('map_chip_act_transfer')), findsOneWidget);
      expect(find.byKey(const ValueKey('map_chip_act_no_loc')), findsNothing);
      expect(find.byKey(const ValueKey('map_chip_act_empty_loc')), findsNothing);
    });

    testWidgets('Req 4: Selecting transport activity in day planner displays Google Maps directions',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final date = DateTime(2026, 6, 1);
      final trip = Trip(
        id: 'trip_dirs_test',
        title: 'West Lake to SeaTac Trip',
        destination: 'Seattle, USA',
        startDate: date,
        endDate: date.add(const Duration(days: 2)),
        startLocation: 'SEA',
        endLocation: 'SEA',
        ownerId: 'user_dirs',
        inviteCode: 'DIRS-01',
        members: const {'user_dirs': MemberRole.owner},
        createdAt: date,
        updatedAt: date,
      );

      final actTransport = Activity(
        id: 'act_bellevue_to_sea',
        tripId: trip.id,
        date: date,
        startTime: '08:00',
        endTime: '08:35',
        title: 'Transfer to SeaTac Airport',
        fromLocation: '3942 West Lake Sammish Pkwy SE, Bellevue WA 98008, USA',
        toLocation: 'Seattle-Tacoma International Airport (SEA)',
        category: ActivityCategory.transport,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DayPlannerMapPanel(
              trip: trip,
              date: date,
              dayNumber: 1,
              dayActivities: [actTransport],
              defaultCountry: 'USA',
              selectedActivity: actTransport,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Google Maps directions badge and duration/distance
      expect(find.text('DIRECTIONS'), findsOneWidget);
      expect(find.text('Google Maps Route'), findsOneWidget);
      expect(find.textContaining('via I-405 S'), findsOneWidget);
      expect(find.textContaining('30 mins'), findsOneWidget);
      expect(find.textContaining('18.9 mi'), findsOneWidget);

      // Verify origin and destination in detail card
      expect(find.textContaining('3942 West Lake Sammish'), findsOneWidget);
      expect(find.textContaining('Seattle-Tacoma'), findsOneWidget);

      // Verify transport directions painter is rendered on canvas
      final customPaints = find.byType(CustomPaint);
      expect(customPaints, findsWidgets);
    });
  });
}

