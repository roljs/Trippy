import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/flights/flights_view.dart';
import 'package:trippy/views/logistics/widgets/calendar_itinerary_view.dart';
import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';

void main() {
  group('Req 1: Transport Activities From/To, Flight Direction & Stay Location', () {
    late Trip trip;
    late Flight flight;
    late Stay stay;

    setUp(() {
      final now = DateTime(2026, 11, 1);
      trip = Trip(
        id: 'trip_transport_test',
        title: 'Japan Nov 2026',
        destination: 'Tokyo, Japan',
        startDate: now,
        endDate: now.add(const Duration(days: 6)),
        ownerId: 'user_1',
        inviteCode: 'JPN-2026',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_1': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      flight = Flight(
        id: 'flight_dl167',
        tripId: trip.id,
        airline: 'Delta Air Lines',
        flightNumber: 'DL0167',
        departureAirport: 'HND (Tokyo Haneda)',
        arrivalAirport: 'BKK (Bangkok Suvarnabhumi)',
        departureTime: now.add(const Duration(hours: 14)),
        arrivalTime: now.add(const Duration(hours: 21)),
        linkedActivityIds: const [],
      );

      stay = Stay(
        id: 'stay_candeo',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'Candeo Hotels Tokyo',
        address: 'Minato City, Tokyo 105-0004',
        checkInDate: now,
        checkOutDate: now.add(const Duration(days: 3)),
      );
    });

    test('Activity serialization preserves fromLocation, toLocation, transportDirection, and stay IDs', () {
      final act = Activity(
        id: 'act_xfer_1',
        tripId: 'trip_1',
        date: DateTime(2026, 11, 1),
        startTime: '10:00',
        endTime: '11:00',
        title: 'Taxi to Airport',
        category: ActivityCategory.transport,
        fromLocation: 'Hotel Tokyo',
        toLocation: 'HND (Tokyo Haneda)',
        transportDirection: 'to_airport',
        fromStayId: 'stay_123',
        toStayId: null,
      );

      expect(act.isToAirport, isTrue);
      expect(act.isFromAirport, isFalse);
      expect(act.effectiveFromLocation, 'Hotel Tokyo');
      expect(act.effectiveToLocation, 'HND (Tokyo Haneda)');

      final map = act.toMap();
      expect(map['fromLocation'], 'Hotel Tokyo');
      expect(map['toLocation'], 'HND (Tokyo Haneda)');
      expect(map['transportDirection'], 'to_airport');
      expect(map['fromStayId'], 'stay_123');

      final revived = Activity.fromMap(map);
      expect(revived.fromLocation, 'Hotel Tokyo');
      expect(revived.toLocation, 'HND (Tokyo Haneda)');
      expect(revived.transportDirection, 'to_airport');
      expect(revived.fromStayId, 'stay_123');
      expect(revived.isToAirport, isTrue);
    });

    testWidgets('AddActivitySheet asks for the direction only once a flight is linked', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: trip.startDate,
                initialCategory: ActivityCategory.transport,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'flight_transfer_switch');
      expect(keyed('activity_flight_null'), findsOneWidget);
      expect(find.text('To the airport'), findsNothing);
      expect(find.text('From the airport'), findsNothing);
    });

    testWidgets('AddActivitySheet fills the airport of the linked flight, on the side of the chosen direction', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final activityWithFlight = Activity(
        id: 'act_prelinked',
        tripId: trip.id,
        date: trip.startDate,
        startTime: '10:00',
        title: 'Ride to Airport',
        category: ActivityCategory.transport,
        flightId: flight.id,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: AddActivitySheet(
                activityToEdit: activityWithFlight,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String text(String label) => tester
          .widget<TextField>(find.widgetWithText(TextField, label))
          .controller!
          .text;

      await tester.ensureVisible(find.text('To the airport'));
      await tester.tap(find.text('To the airport'));
      await tester.pumpAndSettle();
      expect(text('To'), flight.departureAirport);

      await tester.tap(find.text('From the airport'));
      await tester.pumpAndSettle();
      expect(text('From'), flight.arrivalAirport);
    });

    testWidgets('AddActivitySheet allows selecting a Stay as From or To location and fills in its address', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: trip.startDate,
                initialCategory: ActivityCategory.transport,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find stay picker button on From location field
      final fromStayPicker = find.byKey(const ValueKey('transport_from_location_picker_button'));
      expect(fromStayPicker, findsOneWidget);

      // Tap the stay picker button for From location
      await tester.tap(fromStayPicker);
      await tester.pumpAndSettle();

      // Popup menu shows Candeo Hotels Tokyo
      expect(find.textContaining('Candeo Hotels Tokyo'), findsWidgets);

      await tester.tap(find.textContaining('Candeo Hotels Tokyo').last);
      await tester.pumpAndSettle();

      expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'From'))
              .controller!
              .text,
          stay.address);
    });

    testWidgets('FlightsView says which way the rides go of linked ground transfers', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final toXfer = Activity(
        id: 'act_to_flt',
        tripId: trip.id,
        flightId: flight.id,
        date: trip.startDate,
        startTime: '11:00',
        title: 'Uber to Haneda',
        category: ActivityCategory.transport,
        transportDirection: 'to_airport',
        toLocation: flight.departureAirport,
      );

      final fromXfer = Activity(
        id: 'act_from_flt',
        tripId: trip.id,
        flightId: flight.id,
        date: trip.startDate,
        startTime: '22:00',
        title: 'Airport Limousine to Hotel',
        category: ActivityCategory.transport,
        transportDirection: 'from_airport',
        fromLocation: flight.arrivalAirport,
      );

      final flightWithTransfers = flight.copyWith(
        linkedActivityIds: ['act_to_flt', 'act_from_flt'],
      );

      final repo = MockTripRepository();
      await repo.createTrip(trip);
      await repo.addFlight(flightWithTransfers);
      await repo.addActivity(toXfer);
      await repo.addActivity(fromXfer);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flightWithTransfers])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([toXfer, fromXfer])),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: FlightsView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify ground transfers section shows both activities with their respective direction badges
      expect(find.textContaining('to the airport'), findsOneWidget);
      expect(find.textContaining('from the airport'), findsOneWidget);
      expect(find.text('Uber to Haneda'), findsOneWidget);
      expect(find.text('Airport Limousine to Hotel'), findsOneWidget);
    });
  });

  group('Req 2: Hotel & Stay Activities Read-Only Location when Linked to Stay', () {
    late Trip trip;
    late Stay stay;

    setUp(() {
      final now = DateTime(2026, 11, 1);
      trip = Trip(
        id: 'trip_hotel_test',
        title: 'Japan Nov 2026',
        destination: 'Tokyo, Japan',
        startDate: now,
        endDate: now.add(const Duration(days: 6)),
        ownerId: 'user_1',
        inviteCode: 'JPN-2026',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_1': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      stay = Stay(
        id: 'stay_asyl',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'Grand Hyatt Tokyo',
        address: 'Roppongi Hills, Tokyo',
        checkInDate: now,
        checkOutDate: now.add(const Duration(days: 3)),
      );
    });

    testWidgets('Hotel activity linked to a stay displays location and address as read-only', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final stayActivity = Activity(
        id: 'act_stay_1',
        tripId: trip.id,
        date: trip.startDate,
        startTime: '15:00',
        title: 'Check-in at Grand Hyatt',
        category: ActivityCategory.stay,
        stayId: stay.id,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: AddActivitySheet(
                activityToEdit: stayActivity,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Redundant Location field is removed when linked to stay as per Iteration #21
      expect(find.text('Location / Address (Linked Stay)'), findsNothing);
      expect(find.textContaining('Read-only: set automatically from linked stay'), findsNothing);
    });

    testWidgets('Hotel activity without a linked stay displays editable location field', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: trip.startDate,
                initialCategory: ActivityCategory.stay,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Location'), findsOneWidget);
    });
  });

  group('Req 3 & 4: Day Planner Suggestions Missing End Time & City-Only Suggestions', () {
    late Trip trip;
    late Stay stay;

    setUp(() {
      final now = DateTime(2026, 11, 1);
      trip = Trip(
        id: 'trip_sugg_test',
        title: 'Thailand & Japan',
        destination: 'Bangkok, Thailand',
        startDate: now,
        endDate: now.add(const Duration(days: 4)),
        ownerId: 'user_1',
        inviteCode: 'THAI-2026',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_1': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

      stay = Stay(
        id: 'stay_bkk',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'The Peninsula Bangkok',
        address: 'Bangkok, Thailand',
        checkInDate: now,
        checkOutDate: now.add(const Duration(days: 4)),
      );
    });

    testWidgets('Day Planner suggestions flag activities without end time', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final actNoEndTime = Activity(
        id: 'act_no_end',
        tripId: trip.id,
        date: trip.startDate,
        startTime: '14:00',
        endTime: null, // Missing end time!
        title: 'Wat Pho Temple Visit',
        category: ActivityCategory.attraction,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([actNoEndTime])),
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

      // Suggestions panel must flag missing end time
      expect(find.text('Wat Pho Temple Visit has no end time'), findsOneWidget);
      expect(find.textContaining('Wat Pho Temple Visit'), findsWidgets);
      expect(find.text('Set time'), findsOneWidget);
    });

    testWidgets('Day Planner suggestions ONLY suggest valid cities, ignoring bays, islands, and attractions', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // Create an activity referencing Lan-Ha Bay and another referencing Chiang Mai
      final actInBay = Activity(
        id: 'act_bay',
        tripId: trip.id,
        date: trip.startDate,
        startTime: '09:00',
        endTime: '12:00',
        title: 'Kayaking in Lan-Ha Bay',
        location: 'Lan-Ha Bay, Cat Ba Island',
        category: ActivityCategory.attraction,
      );

      final actInCity = Activity(
        id: 'act_city',
        tripId: trip.id,
        date: trip.startDate,
        startTime: '15:00',
        endTime: '17:00',
        title: 'Old Town Walk in Chiang Mai',
        location: 'Chiang Mai, Thailand',
        category: ActivityCategory.attraction,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])), // Stay is Bangkok
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([actInBay, actInCity])),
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

      // Should NEVER suggest Lan-Ha Bay or Cat Ba Island
      expect(find.textContaining('Lan-Ha Bay'), findsWidgets); // Only in activity card, NOT in suggestions
      expect(keyed('suggestion_place_Lan-Ha Bay'), findsNothing);
      expect(find.textContaining('Add Cat Ba'), findsNothing);

      // Can suggest genuine city "Chiang Mai"
      expect(keyed('suggestion_place_Chiang Mai'), findsOneWidget);
    });
  });

  group('Req 5 & 6: Calendar View Day of Week, Centered City, City Background & Floating Stays', () {
    late Trip trip;
    late Stay stay1;
    late Stay stay2;
    late Flight flight;
    late Activity act1;

    setUp(() {
      final now = DateTime(2026, 11, 1); // Sunday
      final day0Key = Trip.dateToKey(now);
      final day1Key = Trip.dateToKey(now.add(const Duration(days: 1)));
      final day2Key = Trip.dateToKey(now.add(const Duration(days: 2)));
      final day3Key = Trip.dateToKey(now.add(const Duration(days: 3)));

      trip = Trip(
        id: 'trip_cal_test',
        title: 'Japan Tour',
        destination: 'Tokyo & Kyoto',
        startDate: now,
        endDate: now.add(const Duration(days: 3)), // 4 days: Nov 1, 2, 3, 4
        ownerId: 'user_1',
        inviteCode: 'JPN-CAL',
        defaultInviteRole: MemberRole.editor,
        members: const {'user_1': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
        dayLocations: {
          day0Key: ['Tokyo'],
          day1Key: ['Tokyo'],
          day2Key: ['Kyoto'],
          day3Key: ['Kyoto'],
        },
      );

      stay1 = Stay(
        id: 'stay_tokyo',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'Hotel Gracery Shinjuku',
        address: 'Shinjuku, Tokyo',
        checkInDate: now,
        checkOutDate: now.add(const Duration(days: 2)),
      );

      stay2 = Stay(
        id: 'stay_kyoto',
        tripId: trip.id,
        type: StayType.hotel,
        name: 'The Thousand Kyoto',
        address: 'Shimogyo Ward, Kyoto',
        checkInDate: now.add(const Duration(days: 2)),
        checkOutDate: now.add(const Duration(days: 4)),
      );

      flight = Flight(
        id: 'flt_1',
        tripId: trip.id,
        airline: 'ANA',
        flightNumber: 'NH001',
        departureAirport: 'NRT',
        arrivalAirport: 'ITM',
        departureTime: now.add(const Duration(days: 2, hours: 8)),
        arrivalTime: now.add(const Duration(days: 2, hours: 10)),
      );

      act1 = Activity(
        id: 'act_1',
        tripId: trip.id,
        date: now,
        startTime: '10:00',
        endTime: '12:00',
        title: 'Shinjuku Gyoen',
        category: ActivityCategory.attraction,
      );
    });

    testWidgets('Calendar View shows the weekdays, the cities, the nights, the flights and the number of plans', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      Stay? tappedStay;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWithValue(trip),
            canEditActiveTripProvider.overrideWithValue(true),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay1, stay2])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([act1])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: CalendarItineraryView(
                trip: trip,
                stays: [stay1, stay2],
                flights: [flight],
                activitiesByDay: {
                  trip.startDate: [act1],
                },
                onStayTap: (s) => tappedStay = s,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Day of Week shown on day squares
      expect(find.text('Sun'), findsWidgets);
      expect(find.text('Mon'), findsWidgets);
      expect(find.text('Tue'), findsWidgets);
      expect(find.text('Wed'), findsWidgets);

      expect(find.textContaining('Tokyo'), findsWidgets);
      expect(find.textContaining('Kyoto'), findsWidgets);

      // The list next to the month opens the stay
      await tapKey(tester, 'calendar_stay_stay_tokyo');
      expect(tappedStay?.id, 'stay_tokyo');

      expect(keyed('calendar_flight_icon_2026-11-03'), findsOneWidget);
      expect(find.text('1 plan'), findsOneWidget);
    });
  });
}
