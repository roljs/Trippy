import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import 'package:trippy/views/logistics/widgets/compact_itinerary_view.dart';
import 'package:trippy/views/logistics/widgets/day_column_widget.dart';
import '../helpers/day.dart';

void main() {
  group('Compact Itinerary View & Switcher Tests', () {
    late TripBundle thaiBundle;

    setUp(() {
      final file = File('test/fixtures/sample_asia_trip.json');
      final jsonString = file.readAsStringSync();
      thaiBundle = TripDatabaseBundle.fromJson(jsonString).trips.single;
    });

    Widget createTestApp({
      required Trip trip,
      required List<Stay> stays,
      required List<Flight> flights,
      required List<Activity> activities,
      ValueChanged<Stay>? onStayTap,
      ValueChanged<Flight>? onFlightTap,
      ValueChanged<Activity>? onActivityTap,
    }) {
      return ProviderScope(
        overrides: [
          activeTripProvider.overrideWithValue(trip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value(stays)),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value(flights)),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value(activities)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LogisticsView(
              onStayTap: onStayTap,
              onFlightTap: onFlightTap,
              onActivityTap: onActivityTap,
            ),
          ),
        ),
      );
    }

    testWidgets('Renders switcher and starts in Full View by default',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createTestApp(
          trip: thaiBundle.trip,
          stays: thaiBundle.stays,
          flights: thaiBundle.flights,
          activities: thaiBundle.activities,
        ),
      );
      await tester.pumpAndSettle();

      // Check view switcher exists
      expect(keyed('itinerary_mode'), findsOneWidget);
      expect(find.text('Full'), findsOneWidget);
      expect(find.text('Compact'), findsOneWidget);

      // Verify Full View widgets are present by default
      expect(find.byType(DayColumnWidget), findsWidgets);
      expect(find.byType(CompactItineraryView), findsNothing);
    });

    testWidgets('Tapping Compact View switches to a row for each of the 25 days',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createTestApp(
          trip: thaiBundle.trip,
          stays: thaiBundle.stays,
          flights: thaiBundle.flights,
          activities: thaiBundle.activities,
        ),
      );
      await tester.pumpAndSettle();

      // Tap on Compact View
      await tester.tap(find.text('Compact'));
      await tester.pumpAndSettle();

      // Verify CompactItineraryView is now active and Full View widgets are gone
      expect(find.byType(CompactItineraryView), findsOneWidget);
      expect(find.byType(DayColumnWidget), findsNothing);

      // A row says where you sleep, where you go and what is planned
      Finder inDay(int day, String text) => find.descendant(
          of: keyed('compact_day_$day'), matching: find.textContaining(text));
      for (var day = 1; day <= 25; day++) {
        expect(keyed('compact_day_$day'), findsOneWidget);
      }
      expect(inDay(1, 'Sun'), findsOneWidget);
      expect(inDay(1, 'Overnight flight'), findsOneWidget);
      expect(inDay(1, '11:25 AM'), findsOneWidget);
      expect(inDay(2, 'APA Hotel Asakusa'), findsWidgets);
      expect(inDay(2, 'Mon'), findsOneWidget);
      expect(inDay(3, 'Nikko'), findsWidgets);
      expect(inDay(14, 'Siem Reap'), findsWidgets);
      expect(inDay(19, 'Bangkok'), findsWidgets);
      expect(inDay(25, 'Wed'), findsOneWidget);
    });

    testWidgets('Tapping Full View switches back to horizontal DayColumn board',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createTestApp(
          trip: thaiBundle.trip,
          stays: thaiBundle.stays,
          flights: thaiBundle.flights,
          activities: thaiBundle.activities,
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Compact View
      await tester.tap(find.text('Compact'));
      await tester.pumpAndSettle();
      expect(find.byType(CompactItineraryView), findsOneWidget);

      // Switch back to Full View
      await tester.tap(find.text('Full'));
      await tester.pumpAndSettle();

      expect(find.byType(CompactItineraryView), findsNothing);
      expect(find.byType(DayColumnWidget), findsWidgets);
    });

    testWidgets('Tapping on a Stay in Compact View triggers onStayTap callback',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      Stay? tappedStay;

      await tester.pumpWidget(
        createTestApp(
          trip: thaiBundle.trip,
          stays: thaiBundle.stays,
          flights: thaiBundle.flights,
          activities: thaiBundle.activities,
          onStayTap: (s) => tappedStay = s,
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Compact View
      await tester.tap(find.text('Compact'));
      await tester.pumpAndSettle();

      await tester.tap(keyed('compact_stay_2'));
      await tester.pumpAndSettle();

      expect(tappedStay, isNotNull);
      expect(tappedStay!.name, 'APA Hotel Asakusa Tawaramachi Ekimae');
    });
  });
}
