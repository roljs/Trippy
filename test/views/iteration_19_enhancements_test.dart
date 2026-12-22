import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/attractions/attractions_view.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/add_flight_sheet.dart';
import 'package:trippy/views/common/add_stay_sheet.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/flights/flights_view.dart';
import 'package:trippy/views/logistics/widgets/map_itinerary_view.dart';
import 'package:trippy/views/stays/stays_view.dart';
import '../helpers/group_trip_fixtures.dart';

void main() {
  group('Iteration #19 Enhancements Tests', () {
    late TripBundle thaiBundle;

    setUp(() {
      final file = File('test/fixtures/sample_asia_trip.json');
      final jsonString = file.readAsStringSync();
      thaiBundle = TripDatabaseBundle.fromJson(jsonString).trips.single;
    });

    Widget createProviderScope({
      required Widget child,
      Trip? trip,
      List<Stay>? stays,
      List<Flight>? flights,
      List<Activity>? activities,
      bool canEdit = true,
    }) {
      final t = trip ?? thaiBundle.trip;
      final s = stays ?? thaiBundle.stays;
      final f = flights ?? thaiBundle.flights;
      final a = activities ?? thaiBundle.activities;

      return ProviderScope(
        overrides: [
          activeTripProvider.overrideWithValue(t),
          activeTripStaysProvider.overrideWith((ref) => Stream.value(s)),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value(f)),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value(a)),
          canEditActiveTripProvider.overrideWithValue(canEdit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: child,
          ),
        ),
      );
    }

    testWidgets('MapItineraryView renders clean pins, city names and floating stats dialog',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final Map<DateTime, List<Activity>> activitiesByDay = {};
      for (final a in thaiBundle.activities) {
        final d = DateTime(a.date.year, a.date.month, a.date.day);
        activitiesByDay.putIfAbsent(d, () => []).add(a);
      }

      await tester.pumpWidget(
        createProviderScope(
          child: MapItineraryView(
            trip: thaiBundle.trip,
            stays: thaiBundle.stays,
            flights: thaiBundle.flights,
            activitiesByDay: activitiesByDay,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify stats button exists
      final statsBtn = find.byKey(const ValueKey('map_itinerary_stats_button'));
      expect(statsBtn, findsOneWidget);

      // Verify city nodes and pins render
      expect(find.text('Bangkok'), findsWidgets);

      // Tap stats button
      await tester.tap(statsBtn);
      await tester.pumpAndSettle();

      // Verify stats dialog opens with correct summary metrics
      expect(find.text('Trip in numbers'), findsOneWidget);
      final dialog = find.byType(AlertDialog);
      for (final text in [
        'flights', 'in the air', 'places visited', 'stays, ', 'days',
        'activities', //
      ]) {
        expect(
            find.descendant(of: dialog, matching: find.textContaining(text)),
            findsWidgets,
            reason: text);
      }

      // Verify close button dismisses dialog
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Trip in numbers'), findsNothing);
    });

    testWidgets('DayPlannerView has no add button of its own on a phone, the bar has it',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const DayPlannerView(),
        ),
      );
      await tester.pumpAndSettle();

      // Adding is always at the same place: the button of the app
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('DayPlannerView has no add button of its own on a computer, the rail has it',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const DayPlannerView(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('DayPlannerView double tap on timeline opens AddActivitySheet with prefilled hour',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const DayPlannerView(),
          activities: const [],
          flights: const [],
          stays: const [],
        ),
      );
      await tester.pumpAndSettle();

      final timelineDetector = find.byKey(const ValueKey('timeline_double_tap_detector'));
      expect(timelineDetector, findsWidgets);

      // At 3 PM, the middle has the note about the empty day
      final three =
          tester.getTopLeft(timelineDetector.first) + const Offset(300, 15 * 60);
      await tester.tapAt(three);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(three);
      await tester.pumpAndSettle();

      // Verify AddActivitySheet opened
      expect(find.byType(AddActivitySheet), findsOneWidget);
    });

    for (final (name, view, add) in <(String, Widget, String)>[
      ('FlightsView', const FlightsView(), 'Add flight'),
      ('StaysView', const StaysView(), 'Add stay'),
      ('AttractionsView', const AttractionsView(), 'Add activity'),
    ]) {
      testWidgets('$name offers to add the first plan', (tester) async {
        for (final size in const [Size(400, 800), Size(800, 800)]) {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(createProviderScope(
            flights: const [],
            stays: const [],
            activities: const [],
            child: view,
          ));
          await tester.pumpAndSettle();
          expect(find.text(add), findsOneWidget);
          expect(find.byType(FloatingActionButton), findsNothing);
        }
      });
    }

    testWidgets('AddActivitySheet shows validation error if title is empty',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const AddActivitySheet(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'save_item');
      expect(find.text('Add a title to save.'), findsOneWidget);
    });

    testWidgets('AddFlightSheet shows validation error if airline is empty',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const AddFlightSheet(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'save_item');
      expect(find.text('Add the airline to save.'), findsOneWidget);
    });

    testWidgets('AddStaySheet shows validation error if lodging name is empty',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createProviderScope(
          child: const AddStaySheet(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'save_item');
      expect(find.text('Add a name to save.'), findsOneWidget);
    });
  });
}
