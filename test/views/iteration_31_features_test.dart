import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/activity_directions_dialog.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/location_selection_dialog.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/day_planner/widgets/day_route_directions_dialog.dart';
import 'package:trippy/views/logistics/widgets/activity_card_widget.dart';

class _TestFocusedTripDateNotifier extends FocusedTripDateNotifier {
  final DateTime _initial;
  _TestFocusedTripDateNotifier(this._initial);
  @override
  DateTime? build() => _initial;
}

void main() {
  group('Iteration #31 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate1 = DateTime(2026, 11, 1);
    final testDate2 = DateTime(2026, 11, 2);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter31',
        title: 'Thailand Explorer',
        destination: 'Bangkok, Thailand',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 4),
        startLocation: 'Bangkok (BKK)',
        endLocation: 'Bangkok (BKK)',
        ownerId: 'user_test_31',
        inviteCode: 'TRIP31',
        members: {'user_test_31': MemberRole.owner},
        dayLocations: {
          Trip.dateToKey(DateTime(2026, 11, 1)): ['Bangkok'],
          Trip.dateToKey(DateTime(2026, 11, 2)): ['Chiang Mai'],
          Trip.dateToKey(DateTime(2026, 11, 3)): ['Chiang Mai'],
          Trip.dateToKey(DateTime(2026, 11, 4)): ['Bangkok'],
        },
        createdAt: DateTime(2026, 10, 1),
        updatedAt: DateTime(2026, 10, 1),
      );
      await mockRepo.createTrip(testTrip);
    });

    tearDown(() {
      AttachmentStorage.testOverride = null;
    });

    // -------------------------------------------------------------------------
    // Requirement 1 & 6: Multiple Locations in AddActivitySheet (Attraction & Custom)
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1 & 6: AddActivitySheet allows adding multiple locations to Attraction and saves concurrently',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(
                initialCategory: ActivityCategory.attraction,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter activity title
      final titleField = find.widgetWithText(TextField, 'Activity Title');
      expect(titleField, findsOneWidget);
      await tester.enterText(titleField, 'Bangkok Highlights Tour');

      // First location input is present
      final firstLocField = find.byKey(const ValueKey('location_field_0'));
      expect(firstLocField, findsOneWidget);
      await tester.enterText(firstLocField, 'Grand Palace, Bangkok');

      // "Add Another Location" button is available
      final addLocBtn =
          find.byKey(const ValueKey('add_location_input_button'));
      expect(addLocBtn, findsOneWidget);
      await tester.tap(addLocBtn);
      await tester.pumpAndSettle();

      // Now 2 location fields exist
      final secondLocField = find.byKey(const ValueKey('location_field_1'));
      expect(secondLocField, findsOneWidget);
      await tester.enterText(secondLocField, 'Wat Pho, Bangkok');

      // Remove button exists for multiple locations
      expect(find.byKey(const ValueKey('remove_location_button_1')),
          findsOneWidget);

      // Save activity
      final saveBtn = find.widgetWithText(ElevatedButton, 'Add to Day');
      expect(saveBtn, findsOneWidget);
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verify activity was added with both locations
      final activities = await mockRepo.getActivities(testTrip.id);
      expect(activities.length, 1);
      final savedAct = activities.first;
      expect(savedAct.title, 'Bangkok Highlights Tour');
      expect(savedAct.locations,
          ['Grand Palace, Bangkok', 'Wat Pho, Bangkok']);
      // Primary location is the first one
      expect(savedAct.primaryLocation, 'Grand Palace, Bangkok');
      expect(savedAct.location, 'Grand Palace, Bangkok');
    });

    // -------------------------------------------------------------------------
    // Requirement 2: "Multiple Locations" Indicator in Day View & ActivityCardWidget
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 2.a: ActivityCardWidget displays "Multiple Locations" for multi-location activity',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final multiLocAct = Activity(
        id: 'act_multi_1',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        endTime: '14:00',
        title: 'Historic Bangkok Tour',
        locations: ['Grand Palace', 'Wat Pho', 'Wat Arun'],
        location: 'Grand Palace',
        category: ActivityCategory.attraction,
      );

      // Verify in ActivityCardWidget
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ActivityCardWidget(
                activity: multiLocAct,
                dayActivities: [multiLocAct],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Multiple Locations'), findsOneWidget);
    });

    testWidgets(
        'Req 2.b: DayPlannerView displays "Multiple Locations" for multi-location activity and counts all stops in route directions',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final multiLocAct = Activity(
        id: 'act_multi_1',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        endTime: '11:00',
        title: 'Historic Bangkok Tour',
        locations: ['Grand Palace', 'Wat Pho', 'Wat Arun'],
        location: 'Grand Palace',
        category: ActivityCategory.attraction,
      );

      await mockRepo.addActivity(multiLocAct);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            focusedTripDateProvider.overrideWith(
                () => _TestFocusedTripDateNotifier(testDate1)),
            activitiesByDayProvider.overrideWith(
                (ref) => {testDate1: [multiLocAct]}),
            activeTripActivitiesProvider.overrideWith(
                (ref) => Stream.value([multiLocAct])),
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

      // "Multiple Locations" appears on the activity timeline card
      expect(find.text('Multiple Locations'), findsOneWidget);

      // Route stops count reflects all 3 locations + 1 wake up + 1 sleep at = 5 locations
      expect(find.byTooltip('Day Route Directions (5 locations)'),
          findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 1.b: DayRouteDirectionsDialog considers all locations
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1.b: DayRouteDirectionsDialog creates stops for all locations of multi-location activity',
        (tester) async {
      final multiLocAct = Activity(
        id: 'act_multi_stops',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        endTime: '14:00',
        title: 'Bangkok Temples',
        locations: ['Grand Palace, Bangkok', 'Wat Pho, Bangkok'],
        location: 'Grand Palace, Bangkok',
        category: ActivityCategory.attraction,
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
                      wakeUpTitle: 'Home',
                      wakeUpLocation: 'Home',
                      sleepAtTitle: 'Home',
                      sleepAtLocation: 'Home',
                      dayActivities: [multiLocAct],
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

      // Both locations appear as route stop items
      expect(find.text('Bangkok Temples (1/2)'), findsOneWidget);
      expect(find.text('Bangkok Temples (2/2)'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 3 & 4: Transport Directions Dialog with From/To and "..." pickers
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3 & 4: Transport activity shows Get Directions dialog with preselected From/To and "..." picker icons',
        (tester) async {
      final transportAct = Activity(
        id: 'act_ferry_boat',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '11:00',
        endTime: '11:45',
        title: 'Chao Phraya Express Ferry',
        category: ActivityCategory.transport,
        fromLocation: 'Sathorn Pier, Bangkok',
        toLocation: 'Tha Tien Pier, Bangkok',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ActivityCardWidget(
                activity: transportAct,
                dayActivities: [transportAct],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap directions button on transport card
      final directionsBtn =
          find.byKey(ValueKey('activity_directions_${transportAct.id}'));
      expect(directionsBtn, findsOneWidget);
      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      // Intermediate dialog opens (NOT bypassed!)
      expect(find.byType(ActivityDirectionsDialog), findsOneWidget);

      // "From" is pre-selected to transport fromLocation
      final fromField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('directions_from_field')));
      expect(fromField.controller?.text, 'Sathorn Pier, Bangkok');

      // "To" is pre-selected to transport toLocation
      final toField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('directions_to_field')));
      expect(toField.controller?.text, 'Tha Tien Pier, Bangkok');

      // Both fields have "..." location picker buttons
      final fromPicker = find.byKey(
          const ValueKey('directions_from_location_picker_button'));
      final toPicker = find
          .byKey(const ValueKey('directions_to_location_picker_button'));
      expect(fromPicker, findsOneWidget);
      expect(toPicker, findsOneWidget);

      // Tapping "..." on To field opens LocationSelectionDialog
      await tester.tap(toPicker);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 5: Day Filter in LocationSelectionDialog
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 5: LocationSelectionDialog has day filter selector, filters all 3 tabs, and displays multi-location activities as individual options',
        (tester) async {
      final stayDay1 = Stay(
        id: 'stay_bangkok',
        tripId: testTrip.id,
        name: 'Mandarin Oriental Bangkok',
        type: StayType.hotel,
        checkInDate: DateTime(2026, 11, 1),
        checkOutDate: DateTime(2026, 11, 2),
      );

      final stayDay2 = Stay(
        id: 'stay_chiangmai',
        tripId: testTrip.id,
        name: 'Rachamankha Chiang Mai',
        type: StayType.hotel,
        checkInDate: DateTime(2026, 11, 2),
        checkOutDate: DateTime(2026, 11, 4),
      );

      final multiLocActDay1 = Activity(
        id: 'act_bkk_tour',
        tripId: testTrip.id,
        date: testDate1,
        startTime: '10:00',
        title: 'Bangkok City Tour',
        locations: ['Wat Phra Kaew', 'Jim Thompson House'],
        category: ActivityCategory.attraction,
      );

      final actDay2 = Activity(
        id: 'act_cnx_temple',
        tripId: testTrip.id,
        date: testDate2,
        startTime: '14:00',
        title: 'Wat Phra That Doi Suthep',
        location: 'Doi Suthep, Chiang Mai',
        category: ActivityCategory.attraction,
      );

      final flightDay2 = Flight(
        id: 'flight_bkk_cnx',
        tripId: testTrip.id,
        airline: 'Thai Airways',
        flightNumber: 'TG 102',
        departureAirport: 'Bangkok (BKK)',
        arrivalAirport: 'Chiang Mai (CNX)',
        departureTime: DateTime(2026, 11, 2, 8, 0),
        arrivalTime: DateTime(2026, 11, 2, 9, 15),
      );

      LocationSelectionResult? chosenResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () async {
                    chosenResult = await LocationSelectionDialog.show(
                      context: context,
                      stays: [stayDay1, stayDay2],
                      dayActivities: [multiLocActDay1],
                      allActivities: [multiLocActDay1, actDay2],
                      dayFlights: [],
                      allFlights: [flightDay2],
                      tripDays: testTrip.daysList,
                      initialDate: testDate1,
                    );
                  },
                  child: const Text('Open Picker'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      // Top day selector exists with navigation buttons and dropdown
      expect(find.byKey(const ValueKey('location_picker_prev_day_button')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('location_picker_day_dropdown')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('location_picker_next_day_button')),
          findsOneWidget);

      // Currently on Day 1 of 4
      expect(find.text('Day 1 of 4'), findsOneWidget);

      // 1. Tab 1 (Stays): Mandarin Oriental is shown (active on Day 1)
      expect(find.text('Mandarin Oriental Bangkok'), findsOneWidget);
      expect(find.text('Rachamankha Chiang Mai'), findsNothing);

      // 2. Tab 2 (Activities):
      await tester.tap(find.byIcon(Icons.local_activity_rounded));
      await tester.pumpAndSettle();

      // Multi-location activity on Day 1 is expanded into individual rows with (1/2) and (2/2)
      expect(find.text('Bangkok City Tour (1/2)'), findsOneWidget);
      expect(find.text('Wat Phra Kaew'), findsOneWidget);
      expect(find.text('Bangkok City Tour (2/2)'), findsOneWidget);
      expect(find.text('Jim Thompson House'), findsOneWidget);

      // 3. Switch Day filter to Day 2 using the Next Day chevron button
      final nextDayBtn =
          find.byKey(const ValueKey('location_picker_next_day_button'));
      await tester.tap(nextDayBtn);
      await tester.pumpAndSettle();

      // Day header now shows Day 2 of 4
      expect(find.text('Day 2 of 4'), findsOneWidget);

      // On Day 2, Activities tab now shows Wat Phra That Doi Suthep
      expect(find.text('Wat Phra That Doi Suthep'), findsOneWidget);
      expect(find.text('Bangkok City Tour (1/2)'), findsNothing);

      // Check Tab 3 (Airports) for Day 2:
      await tester.tap(find.byIcon(Icons.flight_rounded));
      await tester.pumpAndSettle();

      // Flight TG 102 airports appear on Day 2
      expect(find.text('Bangkok (BKK)'), findsOneWidget);
      expect(find.text('Chiang Mai (CNX)'), findsOneWidget);

      // Check Tab 1 (Stays) for Day 2:
      await tester.tap(find.byIcon(Icons.hotel_rounded));
      await tester.pumpAndSettle();

      // Rachamankha Chiang Mai is now active on Day 2
      expect(find.text('Rachamankha Chiang Mai'), findsOneWidget);

      // Selecting a stay returns the location
      await tester.tap(find.text('Rachamankha Chiang Mai'));
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsNothing);
      expect(chosenResult?.location, 'Rachamankha Chiang Mai');
      expect(chosenResult?.stayId, 'stay_chiangmai');
    });
  });
}
