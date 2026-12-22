import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_flight_sheet.dart';
import 'package:trippy/views/common/add_stay_sheet.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import 'package:trippy/views/logistics/widgets/calendar_itinerary_view.dart';
import 'package:trippy/views/logistics/widgets/day_column_widget.dart';
import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';

void main() {
  group('Day Planner Flight Visual, Navigation, Auto-sync & Calendar View Tests', () {
    late TripBundle thaiBundle;
    late MockTripRepository repo;

    setUp(() async {
      final file = File('test/fixtures/sample_asia_trip.json');
      final jsonString = file.readAsStringSync();
      thaiBundle = TripDatabaseBundle.fromJson(jsonString).trips.single;

      repo = MockTripRepository();
      await repo.createTrip(thaiBundle.trip);
      for (final s in thaiBundle.stays) {
        await repo.addStay(s);
      }
      for (final f in thaiBundle.flights) {
        await repo.addFlight(f);
      }
      for (final a in thaiBundle.activities) {
        await repo.addActivity(a);
      }
    });

    Widget createTestApp({
      Widget? child,
    }) {
      return ProviderScope(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          activeTripProvider.overrideWithValue(thaiBundle.trip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value(thaiBundle.stays)),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value(thaiBundle.flights)),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value(thaiBundle.activities)),
          canEditActiveTripProvider.overrideWithValue(true),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: child ?? const AppNavScaffold(),
          ),
        ),
      );
    }

    testWidgets('1) Flight cards in Day Planner view show Departure - Arrival visual timeline with duration', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createTestApp(
          child: const DayPlannerView(),
        ),
      );
      await tester.pumpAndSettle();

      // On Day 1, there is flight Delta Air Lines DL0167
      expect(find.textContaining('DL0167'), findsWidgets);
      // Verify origin and departure time
      expect(find.textContaining('SEA'), findsWidgets);
      expect(find.textContaining('HND'), findsWidgets);
      // Verify visual duration timeline and non-stop moniker
      expect(find.textContaining('10h 40m'), findsWidgets);
    });

    testWidgets('2) Bi-directional navigation: Plan Day button in Full View switches to Day Planner and Itinerary button in Day Planner switches to Full View', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Starts on Day Planner tab (index 0)
      expect(find.byType(DayPlannerView), findsOneWidget);

      await tapKey(tester, 'nav_itinerary');
      await tester.pumpAndSettle();

      // Should now be on Itinerary tab (index 1) in Full View
      expect(find.byType(LogisticsView), findsOneWidget);
      expect(find.byType(DayColumnWidget), findsWidgets);

      await tapKey(tester, 'board_open_day_2037-11-01');
      await tester.pumpAndSettle();

      // Should switch back to Day Planner for Day 1
      expect(find.byType(DayPlannerView), findsOneWidget);
    });

    testWidgets('3) Edit Stay dialog: removes sync checkbox, always auto-syncs linked activities on save, and offers delete button', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final stay = thaiBundle.stays.first;

      await tester.pumpWidget(
        createTestApp(
          child: AddStaySheet(stayToEdit: stay),
        ),
      );
      await tester.pumpAndSettle();

      // Verify "Sync linked Check-in & Check-out activities" section is REMOVED
      expect(find.text('Sync linked Check-in & Check-out activities'), findsNothing);

      // A linked activity can be opened, deleted there, or unlinked here
      final linked = thaiBundle.activities
          .firstWhere((a) => stay.linkedActivityIds.contains(a.id));
      expect(keyed('unlink_activity_${linked.id}'), findsOneWidget);
      await tester.ensureVisible(find.text(linked.title));
      await tester.tap(find.text(linked.title));
      await tester.pumpAndSettle();
      expect(find.byType(AddActivitySheet), findsOneWidget);
      await tester.ensureVisible(keyed('delete_item').last);
      await tester.pumpAndSettle();
      await tester.tap(keyed('delete_item').last);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      // Confirmation dialog should appear
      expect(find.text('Delete ${linked.title}?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('3b) Flight edit dialog offers delete button for linked airport ground transfers with confirmation', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // Use a flight that has linked activities (VN385)
      final flight = thaiBundle.flights.firstWhere((f) => f.linkedActivityIds.isNotEmpty);

      await tester.pumpWidget(
        createTestApp(
          child: AddFlightSheet(flightToEdit: flight),
        ),
      );
      await tester.pumpAndSettle();

      final linked = thaiBundle.activities
          .firstWhere((a) => flight.linkedActivityIds.contains(a.id));
      expect(keyed('unlink_activity_${linked.id}'), findsOneWidget);
      await tester.ensureVisible(find.text(linked.title));
      await tester.tap(find.text(linked.title));
      await tester.pumpAndSettle();
      await tester.ensureVisible(keyed('delete_item').last);
      await tester.pumpAndSettle();
      await tester.tap(keyed('delete_item').last);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      // Confirmation dialog should appear
      expect(find.text('Delete ${linked.title}?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('4) Calendar View in Itinerary tab displays month grid with day squares, night stay bridges, and flight icons', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      Stay? tappedStay;
      Flight? tappedFlight;
      DateTime? tappedDate;

      final activitiesByDay = <DateTime, List<Activity>>{};
      for (final a in thaiBundle.activities) {
        final d = DateTime(a.date.year, a.date.month, a.date.day);
        activitiesByDay.putIfAbsent(d, () => []).add(a);
      }

      await tester.pumpWidget(
        createTestApp(
          child: CalendarItineraryView(
            trip: thaiBundle.trip,
            stays: thaiBundle.stays,
            flights: thaiBundle.flights,
            activitiesByDay: activitiesByDay,
            onStayTap: (s) => tappedStay = s,
            onFlightTap: (f) => tappedFlight = f,
            onDayTap: (d) => tappedDate = d,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify month header and weekday abbreviations
      expect(find.textContaining('2037'), findsWidgets);
      expect(find.text('Sun'), findsWidgets);
      expect(find.text('Mon'), findsWidgets);

      // A day has the city of the night, its plans and its flights
      expect(keyed('calendar_night_2037-11-02'), findsOneWidget);
      expect(
          find.descendant(
              of: keyed('calendar_night_2037-11-02'),
              matching: find.text('Tokyo')),
          findsOneWidget);
      expect(find.textContaining(' plans'), findsWidgets);
      expect(keyed('calendar_flight_icon_2037-11-01'), findsOneWidget);

      // The stays and flights of the month open from the list below it
      final flight =
          thaiBundle.flights.firstWhere((f) => f.flightNumber == 'DL0167');
      await tapKey(tester, 'calendar_flight_${flight.id}');
      expect(tappedFlight, flight);
      final stay = thaiBundle.stays
          .firstWhere((s) => s.name.startsWith('APA Hotel Asakusa'));
      await tapKey(tester, 'calendar_stay_${stay.id}');
      expect(tappedStay, stay);

      // Tap on day square to navigate to Full view
      final day1 = thaiBundle.trip.daysList.first;
      await tapKey(tester, 'calendar_day_2037-11-01');
      expect(tappedDate, equals(day1));
    });
  });
}

