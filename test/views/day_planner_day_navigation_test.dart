import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import '../helpers/day.dart';

void main() {
  group('Day Planner Navigation After Calendar Visit (Regression Test for Bug #3)', () {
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
      ProviderContainer? container,
      Widget? child,
    }) {
      return UncontrolledProviderScope(
        container: container ??
            ProviderContainer(
              overrides: [
                tripRepositoryProvider.overrideWithValue(repo),
                activeTripProvider.overrideWithValue(thaiBundle.trip),
                activeTripStaysProvider.overrideWith((ref) => Stream.value(thaiBundle.stays)),
                activeTripFlightsProvider.overrideWith((ref) => Stream.value(thaiBundle.flights)),
                activeTripActivitiesProvider.overrideWith((ref) => Stream.value(thaiBundle.activities)),
                canEditActiveTripProvider.overrideWithValue(true),
              ],
            ),
        child: MaterialApp(
          home: Scaffold(
            body: child ?? const AppNavScaffold(),
          ),
        ),
      );
    }

    testWidgets('After visiting Calendar and setting focused date, Day Planner can navigate next, prev, and jump without reverting', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          activeTripProvider.overrideWithValue(thaiBundle.trip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value(thaiBundle.stays)),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value(thaiBundle.flights)),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value(thaiBundle.activities)),
          canEditActiveTripProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      // Initially on Day, at the first day of the trip
      final days = thaiBundle.trip.daysList;
      expect(find.byType(DayPlannerView), findsOneWidget);
      expectOpenDay(days[0]);

      // The calendar or another screen asks for a day
      container.read(focusedTripDateProvider.notifier).setDate(days[2]);
      await tester.pumpAndSettle();
      expectOpenDay(days[2]);

      // The strip goes on from there, and is not taken back to that day
      await tapStrip(tester, days[3]);
      expectOpenDay(days[3]);
      await tapStrip(tester, days[4]);
      expectOpenDay(days[4]);
      await tapStrip(tester, days[3]);
      expectOpenDay(days[3]);

      // The list reaches any day
      await pickFromList(tester, 10);
      expectOpenDay(days[9]);
      await tapStrip(tester, days[10]);
      expectOpenDay(days[10]);
    });

    testWidgets('Full View day navigator works consistently with Day Planner', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          activeTripProvider.overrideWithValue(thaiBundle.trip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value(thaiBundle.stays)),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value(thaiBundle.flights)),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value(thaiBundle.activities)),
          canEditActiveTripProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      // Set to Itinerary tab (index 1)
      container.read(navigationProvider.notifier).openItinerary();

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      expect(find.byType(LogisticsView), findsOneWidget);

      // The bar has the day that the board starts at
      Finder barShows(String text) => find.descendant(
          of: keyed('itinerary_day_list_button'),
          matching: find.textContaining(text));
      expect(barShows('Day 1,'), findsOneWidget);
      await pickFromList(tester, 2, button: 'itinerary_day_list_button');
      expect(barShows('Day 2,'), findsOneWidget);
    });
  });
}
