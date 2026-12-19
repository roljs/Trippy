import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/activity_directions_dialog.dart';
import 'package:trippy/views/common/location_selection_dialog.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/day_planner/widgets/day_route_directions_dialog.dart';

class _TestFocusedTripDateNotifier extends FocusedTripDateNotifier {
  final DateTime _initial;
  _TestFocusedTripDateNotifier(this._initial);
  @override
  DateTime? build() => _initial;
}

void main() {
  group('Iteration #32 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate1 = DateTime(2026, 11, 1);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter32',
        title: 'Japan Adventure',
        destination: 'Tokyo, Japan',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 5),
        startLocation: 'Tokyo (HND)',
        endLocation: 'Tokyo (HND)',
        ownerId: 'user_test_32',
        inviteCode: 'TRIP32',
        members: {'user_test_32': MemberRole.owner},
        createdAt: DateTime(2026, 10, 1),
        updatedAt: DateTime(2026, 10, 1),
      );
      await mockRepo.createTrip(testTrip);
    });

    tearDown(() {
      AttachmentStorage.testOverride = null;
    });

    // -------------------------------------------------------------------------
    // Requirement 1: Adaptive Location Lines on Timeline Activity Cards
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1: Activity cards with multiple locations show "Multiple Locations" when short, and individual locations when tall',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // 1. Short activity (duration 60 mins -> cardHeight 60.0 dp, >= 54 and < 72)
      final shortMultiAct = Activity(
        id: 'act_short_multi',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '09:00',
        endTime: '10:00',
        title: 'Quick Temples Walk',
        locations: ['Sensō-ji Temple', 'Asakusa Shrine'],
        location: 'Sensō-ji Temple',
        category: ActivityCategory.attraction,
      );

      // 2. Tall activity (duration 180 mins -> cardHeight 180.0 dp >= 72)
      final tallMultiAct = Activity(
        id: 'act_tall_multi',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '13:00',
        endTime: '16:00',
        title: 'Tokyo Major Highlights',
        locations: ['Meiji Jingu', 'Shinjuku Gyoen', 'Tokyo Tower'],
        location: 'Meiji Jingu',
        category: ActivityCategory.attraction,
      );

      await mockRepo.addActivity(shortMultiAct);
      await mockRepo.addActivity(tallMultiAct);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            focusedTripDateProvider.overrideWith(
                () => _TestFocusedTripDateNotifier(testDate1)),
            activitiesByDayProvider.overrideWith(
                (ref) => {testDate1: [shortMultiAct, tallMultiAct]}),
            activeTripActivitiesProvider.overrideWith(
                (ref) => Stream.value([shortMultiAct, tallMultiAct])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // For the short activity (cardHeight < 72), "Multiple Locations" is displayed
      expect(find.text('Multiple Locations'), findsOneWidget);

      // For the tall activity (cardHeight >= 72), individual locations are displayed
      expect(find.text('Meiji Jingu'), findsOneWidget);
      expect(find.text('Shinjuku Gyoen'), findsOneWidget);
      expect(find.text('Tokyo Tower'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 2: Remove "Select Activity as From location" Icon
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 2: ActivityDirectionsDialog does not contain directions_from_activity_menu and keeps "..." picker',
        (tester) async {
      final act1 = Activity(
        id: 'act_museum',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        endTime: '12:00',
        title: 'Tokyo National Museum',
        location: 'Ueno Park, Tokyo',
        category: ActivityCategory.attraction,
      );

      final act2 = Activity(
        id: 'act_tower',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '14:00',
        endTime: '16:00',
        title: 'Tokyo Skytree',
        location: 'Oshiage, Tokyo',
        category: ActivityCategory.attraction,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityDirectionsDialog(
              currentActivity: act2,
              dayActivities: [act1, act2],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify popup menu icon with tooltip 'Select activity as From location' is REMOVED
      expect(
          find.byKey(const ValueKey('directions_from_activity_menu')),
          findsNothing);
      expect(find.byTooltip('Select activity as From location'), findsNothing);

      // Verify "..." location picker button is PRESENT
      expect(
          find.byKey(const ValueKey('directions_from_location_picker_button')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('directions_to_location_picker_button')),
          findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 3.A: Transport Tab in LocationSelectionDialog
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3.A: LocationSelectionDialog displays 4 tabs including Transport, showing From/To as distinct rows',
        (tester) async {
      final transportAct = Activity(
        id: 'trans_shinkansen',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '08:00',
        endTime: '10:30',
        title: 'Shinkansen Bullet Train',
        category: ActivityCategory.transport,
        fromLocation: 'Tokyo Station, Tokyo',
        toLocation: 'Kyoto Station, Kyoto',
      );

      LocationSelectionResult? pickedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () async {
                    pickedResult = await LocationSelectionDialog.show(
                      context: context,
                      stays: [],
                      dayActivities: [transportAct],
                      initialDate: testDate1,
                    );
                  },
                  child: const Text('Open Location Dialog'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Location Dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      // Verify 4 tabs exist: Stays, Activities, Airports, Transport
      expect(find.text('Stays (0)'), findsOneWidget);
      expect(find.text('Activities (0)'), findsOneWidget);
      expect(find.text('Airports (0)'), findsOneWidget);
      expect(find.text('Transport (2)'), findsOneWidget);

      // Tap on the Transport tab
      await tester.tap(find.text('Transport (2)'));
      await tester.pumpAndSettle();

      // Verify both From and To rows exist with proper titles, subtitles, and keys
      final fromRowKey =
          const ValueKey('location_picker_transport_trans_shinkansen_from');
      final toRowKey =
          const ValueKey('location_picker_transport_trans_shinkansen_to');

      expect(find.byKey(fromRowKey), findsOneWidget);
      expect(find.text('Shinkansen Bullet Train (1/2 - From)'), findsOneWidget);
      expect(find.text('Tokyo Station, Tokyo'), findsOneWidget);

      expect(find.byKey(toRowKey), findsOneWidget);
      expect(find.text('Shinkansen Bullet Train (2/2 - To)'), findsOneWidget);
      expect(find.text('Kyoto Station, Kyoto'), findsOneWidget);

      // Select the "From" row
      await tester.tap(find.byKey(fromRowKey));
      await tester.pumpAndSettle();

      // Dialog dismisses and returns the selected location
      expect(find.byType(LocationSelectionDialog), findsNothing);
      expect(pickedResult?.location, 'Tokyo Station, Tokyo');
    });

    // -------------------------------------------------------------------------
    // Requirement 3.B: DayRouteDirectionsDialog includes Transport To and From stops
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3.B: DayRouteDirectionsDialog creates 2 stops for Transport activity and applies duplicate preselection',
        (tester) async {
      final transportAct = Activity(
        id: 'trans_metro',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '09:00',
        endTime: '09:30',
        title: 'Tokyo Metro Ginza Line',
        category: ActivityCategory.transport,
        fromLocation: 'Hotel Chinzanso', // same as Wake Up!
        toLocation: 'Ginza Crossing, Tokyo',
      );

      final visitAct = Activity(
        id: 'act_shopping',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        endTime: '12:00',
        title: 'Ginza Shopping',
        category: ActivityCategory.attraction,
        location: 'Ginza Crossing, Tokyo',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    DayRouteDirectionsDialog.show(
                      context: context,
                      trip: testTrip,
                      date: testDate1,
                      dayNumber: 1,
                      wakeUpTitle: 'Hotel Chinzanso',
                      wakeUpLocation: 'Hotel Chinzanso',
                      sleepAtTitle: 'Hotel Chinzanso',
                      sleepAtLocation: 'Hotel Chinzanso',
                      dayActivities: [transportAct, visitAct],
                      repo: mockRepo,
                    );
                  },
                  child: const Text('Open Route Dialog'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Route Dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(DayRouteDirectionsDialog), findsOneWidget);

      // Iteration #33: Transport activities are hidden by default
      expect(find.text('Tokyo Metro Ginza Line (1/2)'), findsNothing);

      // Toggle transport stops switch
      final transportToggle =
          find.byKey(const ValueKey('day_route_show_transport_toggle'));
      expect(transportToggle, findsOneWidget);
      await tester.tap(transportToggle);
      await tester.pumpAndSettle();

      // Verify stops are present now:
      // 1. Wake up at Hotel Chinzanso
      // 2. Transport (1/2) From Hotel Chinzanso
      // 3. Transport (2/2) To Ginza Crossing
      // 4. Ginza Shopping
      // 5. Sleep at Hotel Chinzanso
      expect(find.text('Wake up at: Hotel Chinzanso'), findsOneWidget);
      expect(find.text('Tokyo Metro Ginza Line (1/2)'), findsOneWidget);
      expect(find.text('Tokyo Metro Ginza Line (2/2)'), findsOneWidget);
      expect(find.text('Ginza Shopping'), findsOneWidget);
      expect(find.text('Sleep at: Hotel Chinzanso'), findsOneWidget);

      // Iteration #33: Avoid preselecting any locations from activities of type Transport.
      // Non-transport stops are preselected up to 10 stops.
      final wakeUpCheckbox = tester.widget<Checkbox>(
          find.byKey(const ValueKey('route_stop_checkbox_stop_wakeup')));
      expect(wakeUpCheckbox.value, isTrue);

      final transportFromCheckbox = tester.widget<Checkbox>(find
          .byKey(const ValueKey('route_stop_checkbox_stop_act_trans_metro_0')));
      expect(transportFromCheckbox.value, isFalse); // Transport NOT preselected!

      final transportToCheckbox = tester.widget<Checkbox>(find
          .byKey(const ValueKey('route_stop_checkbox_stop_act_trans_metro_1')));
      expect(transportToCheckbox.value, isFalse); // Transport NOT preselected!

      final actCheckbox = tester.widget<Checkbox>(find
          .byKey(const ValueKey('route_stop_checkbox_stop_act_act_shopping')));
      expect(actCheckbox.value, isTrue);

      final sleepAtCheckbox = tester.widget<Checkbox>(
          find.byKey(const ValueKey('route_stop_checkbox_stop_sleepat')));
      expect(sleepAtCheckbox.value, isTrue);
    });

    // -------------------------------------------------------------------------
    // Requirement 3.B: routeStopsCount in DayPlannerView includes Transport stops
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3.B: DayPlannerView routeStopsCount counts 2 stops for transport activities',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final transportAct = Activity(
        id: 'trans_shinkansen',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '08:00',
        endTime: '10:00',
        title: 'Shinkansen',
        category: ActivityCategory.transport,
        fromLocation: 'Tokyo',
        toLocation: 'Kyoto',
      );

      final attractionAct = Activity(
        id: 'act_temple',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '11:00',
        endTime: '13:00',
        title: 'Kiyomizu-dera',
        category: ActivityCategory.attraction,
        location: 'Kyoto',
      );

      await mockRepo.addActivity(transportAct);
      await mockRepo.addActivity(attractionAct);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            focusedTripDateProvider.overrideWith(
                () => _TestFocusedTripDateNotifier(testDate1)),
            activitiesByDayProvider.overrideWith(
                (ref) => {testDate1: [transportAct, attractionAct]}),
            activeTripActivitiesProvider.overrideWith(
                (ref) => Stream.value([transportAct, attractionAct])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Total locations = 1 (Wake up) + 2 (Transport) + 1 (Attraction) + 1 (Sleep at) = 5 locations
      expect(find.byTooltip('Day Route Directions (5 locations)'),
          findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 3.B: Saving transport stop location in DayRouteDirectionsDialog
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3.B: Editing and saving transport stop location updates fromLocation and toLocation',
        (tester) async {
      final transportAct = Activity(
        id: 'trans_bus',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '14:00',
        endTime: '15:00',
        title: 'Highway Bus',
        category: ActivityCategory.transport,
        fromLocation: 'Old Bus Terminal',
        toLocation: 'Hotel Lobby',
      );

      await mockRepo.addActivity(transportAct);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    DayRouteDirectionsDialog.show(
                      context: context,
                      trip: testTrip,
                      date: testDate1,
                      dayNumber: 1,
                      wakeUpTitle: 'Home',
                      wakeUpLocation: 'Home',
                      sleepAtTitle: 'Home',
                      sleepAtLocation: 'Home',
                      dayActivities: [transportAct],
                      repo: mockRepo,
                    );
                  },
                  child: const Text('Open Route Dialog'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Route Dialog'));
      await tester.pumpAndSettle();

      // Iteration #33: Transport stops are hidden by default, turn on toggle to edit
      final transportToggle =
          find.byKey(const ValueKey('day_route_show_transport_toggle'));
      expect(transportToggle, findsOneWidget);
      await tester.tap(transportToggle);
      await tester.pumpAndSettle();

      // Edit "From" stop location (index 0)
      final fromTextField =
          find.widgetWithText(TextFormField, 'Old Bus Terminal');
      expect(fromTextField, findsOneWidget);
      await tester.enterText(fromTextField, 'New Central Bus Station');
      await tester.pumpAndSettle();

      // Tap save button for that stop
      final saveBtn =
          find.byKey(const ValueKey('save_route_location_stop_act_trans_bus_0'));
      expect(saveBtn, findsOneWidget);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verify the activity in mockRepo was updated with new fromLocation
      final activities = await mockRepo.getActivities(testTrip.id);
      final updatedAct = activities.firstWhere((a) => a.id == transportAct.id);
      expect(updatedAct.fromLocation, 'New Central Bus Station');
      expect(updatedAct.toLocation, 'Hotel Lobby');
      expect(updatedAct.location, 'New Central Bus Station → Hotel Lobby');
    });
  });
}
