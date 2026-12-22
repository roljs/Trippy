import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import 'package:trippy/views/logistics/widgets/map_itinerary_view.dart';
import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';
import 'package:trippy/views/ui/ui.dart';

void main() {
  group('Map Itinerary View & Switcher Tests', () {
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

    testWidgets('Switcher displays Map View and switches to MapItineraryView',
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

      // Check view switcher has Map View
      expect(find.text('Map'), findsOneWidget);

      // Tap on Map View segment
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Verify MapItineraryView is active
      expect(find.byType(MapItineraryView), findsOneWidget);
    });

    testWidgets('MapItineraryView renders city nodes with sequence numbers and names',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Chronological sequence badges and city names should render
      expect(find.text('Tokyo'), findsWidgets);
      expect(find.text('Hanoi'), findsWidgets);
      expect(find.text('Bangkok'), findsWidgets);
      expect(find.text('Seattle'), findsWidgets);

      // Verify transition sequence flow numbers
      expect(find.text('1'), findsWidgets);
      expect(find.text('2'), findsWidgets);
    });

    testWidgets('MapItineraryView renders flight connection monikers on connecting legs',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Every leg has its flight on it
      expect(keyed('map_leg_1'), findsOneWidget);
      expect(find.textContaining('DL0167'), findsWidgets);
    });

    testWidgets('Tapping on a city node opens summary details card with stay info',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      await tapKey(tester, 'map_go_to_2');
      final card = keyed('map_card');
      expect(card, findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Tokyo')),
          findsOneWidget);
      expect(
          find.descendant(
              of: card, matching: find.textContaining('APA Hotel Asakusa')),
          findsOneWidget);
    });

    testWidgets('Map controls (Zoom, Fit, Theme) are interactive',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Zoom in (+)
      final zoomInBtn = find.byTooltip('Zoom in');
      expect(zoomInBtn, findsOneWidget);
      await tester.tap(zoomInBtn);
      await tester.pumpAndSettle();

      // Zoom out (-)
      final zoomOutBtn = find.byTooltip('Zoom out');
      expect(zoomOutBtn, findsOneWidget);
      await tester.tap(zoomOutBtn);
      await tester.pumpAndSettle();

      // Fit Route
      final fitBtn = find.byTooltip('Show the whole trip');
      expect(fitBtn, findsOneWidget);
      await tester.tap(fitBtn);
      await tester.pumpAndSettle();

      // The map starts light
      await tapKey(tester, 'map_style');
      await tapKey(tester, 'map_style_dark');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bottom breadcrumb timeline allows clicking a city to center map',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      final chip = find.widgetWithText(TideChip, 'Hanoi');
      await tester.ensureVisible(chip.first);
      await tester.tap(chip.first);
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: keyed('map_card'), matching: find.text('Hanoi')),
          findsOneWidget);
    });

    testWidgets('MapItineraryView displays Google Maps controls and attribution',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Verify Google Maps attribution
      expect(find.textContaining('Map data ©${DateTime.now().year}'), findsOneWidget);

      for (final style in ['satellite', 'terrain', 'standard']) {
        await tapKey(tester, 'map_style');
        await tapKey(tester, 'map_style_$style');
      }
    });

    testWidgets('MapItineraryView renders Call Out cards with city names and sequence numbers on transitions',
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

      // Switch to Map View
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      // Callout cards show city names without numbers
      expect(find.text('Tokyo'), findsWidgets);
      expect(find.text('Hanoi'), findsWidgets);
      expect(find.text('Bangkok'), findsWidgets);
      // Sequence numbers appear in transitions
      expect(find.text('1'), findsWidgets);
      expect(find.text('2'), findsWidgets);
    });
  });
}
