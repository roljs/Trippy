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
import 'package:trippy/views/logistics/widgets/activity_card_widget.dart';

class _TestFocusedTripDateNotifier extends FocusedTripDateNotifier {
  final DateTime _initial;
  _TestFocusedTripDateNotifier(this._initial);
  @override
  DateTime? build() => _initial;
}

void main() {
  group('Iteration #30 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate = DateTime(2026, 11, 2);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter30',
        title: 'Chiang Mai Explorer',
        destination: 'Chiang Mai, Thailand',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 5),
        startLocation: 'Bangkok (BKK)',
        endLocation: 'Bangkok (BKK)',
        ownerId: 'user_test_30',
        inviteCode: 'TRIP30',
        members: {'user_test_30': MemberRole.owner},
        dayLocations: {
          Trip.dateToKey(DateTime(2026, 11, 1)): ['Bangkok'],
          Trip.dateToKey(DateTime(2026, 11, 2)): ['Chiang Mai'],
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
    // Requirement 1: Airports Tab in LocationSelectionDialog & AddActivitySheet
    // -------------------------------------------------------------------------
    testWidgets('Req 1.1: LocationSelectionDialog displays Airports tab and returns selected airport',
        (tester) async {
      final flight1 = Flight(
        id: 'flt_1',
        tripId: testTrip.id,
        airline: 'Thai Airways',
        flightNumber: 'TG 102',
        departureAirport: 'Bangkok (BKK)',
        arrivalAirport: 'Chiang Mai (CNX)',
        departureTime: DateTime(2026, 11, 2, 8, 0),
        arrivalTime: DateTime(2026, 11, 2, 9, 15),
      );

      final stay1 = Stay(
        id: 'stay_1',
        tripId: testTrip.id,
        name: 'Rachamankha Hotel',
        type: StayType.hotel,
        checkInDate: DateTime(2026, 11, 2),
        checkOutDate: DateTime(2026, 11, 4),
      );

      LocationSelectionResult? selectedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () async {
                    selectedResult = await LocationSelectionDialog.show(
                      context: context,
                      stays: [stay1],
                      dayActivities: [],
                      dayFlights: [flight1],
                    );
                  },
                  child: const Text('Open Dialog'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Dialog is open and shows 3 tabs
      expect(find.byType(LocationSelectionDialog), findsOneWidget);
      expect(find.text('Stays (1)'), findsOneWidget);
      expect(find.text('Activities (0)'), findsOneWidget);
      expect(find.text('Airports (2)'), findsOneWidget);

      // Switch to Airports tab
      await tester.tap(find.text('Airports (2)'));
      await tester.pumpAndSettle();

      // Both departure and arrival airports are rendered
      expect(find.byKey(const ValueKey('location_picker_airport_Bangkok (BKK)')), findsOneWidget);
      expect(find.byKey(const ValueKey('location_picker_airport_Chiang Mai (CNX)')), findsOneWidget);
      expect(find.text('Departure • Thai Airways TG 102'), findsOneWidget);
      expect(find.text('Arrival • Thai Airways TG 102'), findsOneWidget);

      // Select Chiang Mai (CNX)
      await tester.tap(find.byKey(const ValueKey('location_picker_airport_Chiang Mai (CNX)')));
      await tester.pumpAndSettle();

      expect(selectedResult, isNotNull);
      expect(selectedResult!.location, 'Chiang Mai (CNX)');
      expect(selectedResult!.stayId, isNull);
    });

    testWidgets('Req 1.2: AddActivitySheet passes dayFlights to all 3 location picker buttons',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final flight1 = Flight(
        id: 'flt_cn_1',
        tripId: testTrip.id,
        airline: 'Bangkok Airways',
        flightNumber: 'PG 215',
        departureAirport: 'Suvarnabhumi Airport (BKK)',
        arrivalAirport: 'Chiang Mai Airport (CNX)',
        departureTime: DateTime(2026, 11, 2, 7, 0),
        arrivalTime: DateTime(2026, 11, 2, 8, 20),
      );
      await mockRepo.addFlight(flight1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight1])),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: testDate,
                initialCategory: ActivityCategory.attraction,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Test standard activity location picker button
      final standardPickerBtn = find.byKey(const ValueKey('standard_location_picker_button'));
      expect(standardPickerBtn, findsOneWidget);
      await tester.tap(standardPickerBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);
      expect(find.text('Airports (2)'), findsOneWidget);
      await tester.tap(find.text('Airports (2)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('location_picker_airport_Chiang Mai Airport (CNX)')));
      await tester.pumpAndSettle();

      // Standard location field text is updated
      expect(find.text('Chiang Mai Airport (CNX)'), findsOneWidget);

      // 2. Switch category to Transport
      final transportChip = find.byKey(const ValueKey('category_chip_transport'));
      await tester.ensureVisible(transportChip);
      await tester.tap(transportChip);
      await tester.pumpAndSettle();

      // 3. Test transport From location picker button
      final fromPickerBtn = find.byKey(const ValueKey('transport_from_location_picker_button'));
      expect(fromPickerBtn, findsOneWidget);
      await tester.tap(fromPickerBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);
      await tester.tap(find.text('Airports (2)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('location_picker_airport_Suvarnabhumi Airport (BKK)')));
      await tester.pumpAndSettle();

      // From location controller is updated
      final fromField = tester.widget<TextField>(find.ancestor(
        of: find.byKey(const ValueKey('transport_from_location_picker_button')),
        matching: find.byType(TextField),
      ));
      expect(fromField.controller?.text, 'Suvarnabhumi Airport (BKK)');

      // 4. Test transport To location picker button
      final toPickerBtn = find.byKey(const ValueKey('transport_to_location_picker_button'));
      expect(toPickerBtn, findsOneWidget);
      await tester.tap(toPickerBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);
      await tester.tap(find.text('Airports (2)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('location_picker_airport_Chiang Mai Airport (CNX)')));
      await tester.pumpAndSettle();

      final toField = tester.widget<TextField>(find.ancestor(
        of: find.byKey(const ValueKey('transport_to_location_picker_button')),
        matching: find.byType(TextField),
      ));
      expect(toField.controller?.text, 'Chiang Mai Airport (CNX)');
    });

    // -------------------------------------------------------------------------
    // Requirement 2: Flight Title Formatting for Wake-Up and Sleep-At
    // -------------------------------------------------------------------------
    testWidgets('Req 2: Display title for flight-backed Wake-Up and Sleep-At is formatted strictly as "Flight: Airline FlightNumber"',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Overnight arrival flight arriving on Day 2 morning (06:00)
      final arrivalFlight = Flight(
        id: 'flt_overnight_arr',
        tripId: testTrip.id,
        airline: 'Singapore Airlines',
        flightNumber: 'SQ 970',
        departureAirport: 'Singapore (SIN)',
        arrivalAirport: 'Bangkok (BKK)',
        departureTime: DateTime(2026, 11, 1, 23, 0),
        arrivalTime: DateTime(2026, 11, 2, 6, 0),
        isOvernight: true,
      );

      // Overnight departure flight departing on Day 2 night (23:30)
      final departingFlight = Flight(
        id: 'flt_overnight_dep',
        tripId: testTrip.id,
        airline: 'Thai Airways',
        flightNumber: 'TG 678',
        departureAirport: 'Bangkok (BKK)',
        arrivalAirport: 'Tokyo (NRT)',
        departureTime: DateTime(2026, 11, 2, 23, 30),
        arrivalTime: DateTime(2026, 11, 3, 7, 0),
        isOvernight: true,
      );

      await mockRepo.addFlight(arrivalFlight);
      await mockRepo.addFlight(departingFlight);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            effectiveActiveTripIdProvider.overrideWith((ref) => testTrip.id),
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([arrivalFlight, departingFlight])),
            focusedTripDateProvider.overrideWith(() => _TestFocusedTripDateNotifier(testDate)),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Double tap header to expand from compact mode so Wake-Up and Sleep-At are shown
      final headerGesture = find.byKey(const ValueKey('day_planner_header_double_tap_gesture'));
      expect(headerGesture, findsOneWidget);
      await tester.tap(headerGesture);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(headerGesture);
      await tester.pumpAndSettle();

      // Check Wake Up title
      expect(find.text('WAKE UP AT'), findsOneWidget);
      expect(find.text('Flight: Singapore Airlines SQ 970'), findsOneWidget);

      // Check Sleep At title
      expect(find.text('SLEEP AT'), findsOneWidget);
      expect(find.text('Flight: Thai Airways TG 678'), findsOneWidget);

      // Verify that the old titles are not present
      expect(find.textContaining('Arrival Flight ('), findsNothing);
      expect(find.textContaining('Overnight Flight:'), findsNothing);
    });

    // -------------------------------------------------------------------------
    // Requirement 3: ActivityDirectionsDialog Swap Button and Inverted Prefill
    // -------------------------------------------------------------------------
    testWidgets('Req 3.1 & 3.2: Inverted prefill, swap button, and no action chips',
        (tester) async {
      final act1 = Activity(
        id: 'act_wat_chedi',
        tripId: testTrip.id,
        date: testDate,
        startTime: '09:00',
        endTime: '11:00',
        title: 'Wat Chedi Luang',
        location: '103 Prapokkloa Rd, Chiang Mai',
        category: ActivityCategory.attraction,
      );

      final act2 = Activity(
        id: 'act_doi_suthep',
        tripId: testTrip.id,
        date: testDate,
        startTime: '13:00',
        endTime: '15:30',
        title: 'Wat Phra That Doi Suthep',
        location: 'Huai Kaeo Rd, Chiang Mai',
        category: ActivityCategory.attraction,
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
                activity: act2,
                dayActivities: [act1, act2],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open directions for act2 (second activity of the day)
      final directionsBtn = find.byKey(ValueKey('activity_directions_${act2.id}'));
      expect(directionsBtn, findsOneWidget);
      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ActivityDirectionsDialog), findsOneWidget);

      // "To" must be prefilled with current activity location
      final toField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_to_field')));
      expect(toField.controller?.text, 'Huai Kaeo Rd, Chiang Mai');

      // "From" must be prefilled with previous activity location
      final fromField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_from_field')));
      expect(fromField.controller?.text, '103 Prapokkloa Rd, Chiang Mai');

      // Verify no ActionChips are present in the dialog
      expect(find.byType(ActionChip), findsNothing);

      // Verify swap button exists and swaps values
      final swapBtn = find.byKey(const ValueKey('reverse_directions_button'));
      expect(swapBtn, findsOneWidget);

      await tester.tap(swapBtn);
      await tester.pumpAndSettle();

      // After swap: "From" has Huai Kaeo Rd and "To" has 103 Prapokkloa Rd
      expect(fromField.controller?.text, 'Huai Kaeo Rd, Chiang Mai');
      expect(toField.controller?.text, '103 Prapokkloa Rd, Chiang Mai');

      // Swap again returns to original state
      await tester.tap(swapBtn);
      await tester.pumpAndSettle();
      expect(fromField.controller?.text, '103 Prapokkloa Rd, Chiang Mai');
      expect(toField.controller?.text, 'Huai Kaeo Rd, Chiang Mai');
    });

    testWidgets('Req 3.3: Opening directions on first activity leaves From empty',
        (tester) async {
      final act1 = Activity(
        id: 'act_wat_chedi_first',
        tripId: testTrip.id,
        date: testDate,
        startTime: '09:00',
        endTime: '11:00',
        title: 'Wat Chedi Luang',
        location: '103 Prapokkloa Rd, Chiang Mai',
        category: ActivityCategory.attraction,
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
                activity: act1,
                dayActivities: [act1],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final directionsBtn = find.byKey(ValueKey('activity_directions_${act1.id}'));
      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      // "To" has current activity
      final toField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_to_field')));
      expect(toField.controller?.text, '103 Prapokkloa Rd, Chiang Mai');

      // "From" is empty because there is no previous activity on that day
      final fromField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_from_field')));
      expect(fromField.controller?.text, isEmpty);
    });
  });
}
