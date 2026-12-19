import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/core/utils/home_location_helper.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/activity_directions_dialog.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/location_selection_dialog.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/day_planner/widgets/day_route_directions_dialog.dart';
import 'package:trippy/views/logistics/widgets/activity_card_widget.dart';
import 'package:trippy/views/settings/settings_screen.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:trippy/services/auth/auth_service.dart';

class _FakeActiveTripIdNotifier extends ActiveTripIdNotifier {
  final String? _initialId;
  _FakeActiveTripIdNotifier(this._initialId);

  @override
  String? build() => _initialId;
}

class _FakeUser extends Fake implements User {
  @override
  final String uid = 'user_test_28';
  @override
  final String email = 'user28@example.com';
  @override
  final String? displayName = 'Test User 28';
  @override
  final String? photoURL = null;
  @override
  final bool isAnonymous = false;
}

class _FakeAuthService extends Fake implements AuthService {
  final User? _user;
  _FakeAuthService([this._user]);

  @override
  User? get currentUser => _user;
}

void main() {
  group('Iteration #28 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate = DateTime(2026, 11, 1);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter28',
        title: 'Bangkok Adventure',
        destination: 'Bangkok, Thailand',
        startDate: testDate,
        endDate: DateTime(2026, 11, 5),
        startLocation: 'Bangkok Airport (BKK)',
        endLocation: 'Bangkok Airport (BKK)',
        ownerId: 'user_test_28',
        inviteCode: 'TRIP28',
        members: {'user_test_28': MemberRole.owner},
        dayLocations: {
          Trip.dateToKey(testDate): ['Bangkok'],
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
    // Requirement 1: Activity Directions Dialog
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1.1 & 1.2: Directions button in ActivityCardWidget opens dialog with prepopulated stops',
        (tester) async {
      final act1 = Activity(
        id: 'act_grand_palace',
        tripId: testTrip.id,
        date: testDate,
        startTime: '09:00',
        endTime: '11:00',
        title: 'Grand Palace',
        location: 'Na Phra Lan Rd, Bangkok',
        category: ActivityCategory.attraction,
      );

      final act2 = Activity(
        id: 'act_wat_pho',
        tripId: testTrip.id,
        date: testDate,
        startTime: '11:30',
        endTime: '13:00',
        title: 'Wat Pho',
        location: 'Sanam Chai Rd, Bangkok',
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

      // Find the Directions button next to location
      final directionsBtn = find.byKey(ValueKey('activity_directions_${act2.id}'));
      expect(directionsBtn, findsOneWidget);

      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      // ActivityDirectionsDialog should be open
      expect(find.byType(ActivityDirectionsDialog), findsOneWidget);

      // "To" is prepopulated with current activity location
      final toField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_to_field')));
      expect(toField.controller?.text, 'Sanam Chai Rd, Bangkok');

      // "From" is prepopulated with previous non-transport activity location
      final fromField = tester.widget<TextFormField>(find.byKey(const ValueKey('directions_from_field')));
      expect(fromField.controller?.text, 'Na Phra Lan Rd, Bangkok');

      // Swap button is present
      expect(find.byKey(const ValueKey('reverse_directions_button')), findsOneWidget);

      // Action chips underneath From/To are removed in Iteration #30
      expect(find.byKey(const ValueKey('activity_chip_to_act_wat_pho')), findsNothing);

      // Tap "Show Directions" button closes dialog
      final showDirectionsBtn = find.byKey(const ValueKey('show_directions_button'));
      expect(showDirectionsBtn, findsOneWidget);
      await tester.tap(showDirectionsBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ActivityDirectionsDialog), findsNothing);
    });

    testWidgets(
        'Req 1.3: Transport activities with two locations directly launch directions without dialog',
        (tester) async {
      final transportAct = Activity(
        id: 'act_ferry',
        tripId: testTrip.id,
        date: testDate,
        startTime: '13:00',
        endTime: '13:30',
        title: 'Chao Phraya Ferry',
        category: ActivityCategory.transport,
        fromLocation: 'Tha Chang Pier',
        toLocation: 'Wat Arun Pier',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      ActivityDirectionsDialog.openDirectionsForActivity(
                        context: context,
                        activity: transportAct,
                        dayActivities: [transportAct],
                        configuredHomeAddress: null,
                      );
                    },
                    child: const Text('Open Transport Directions'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Transport Directions'));
      await tester.pumpAndSettle();

      // Iteration 31 Requirement 3: Transport activities now show the intermediate directions dialog
      expect(find.byType(ActivityDirectionsDialog), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 2: Repurposed Header Map Button & Route Directions Dialog
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 2: Header map button has badge with route count and opens DayRouteDirectionsDialog',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final act1 = Activity(
        id: 'act_museum',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:00',
        endTime: '12:00',
        title: 'National Museum',
        location: 'Na Phra That Rd, Bangkok',
        category: ActivityCategory.attraction,
      );

      final act2 = Activity(
        id: 'act_park',
        tripId: testTrip.id,
        date: testDate,
        startTime: '14:00',
        endTime: '16:00',
        title: 'Lumphini Park',
        location: 'Rama IV Rd, Bangkok',
        category: ActivityCategory.attraction,
      );

      await mockRepo.addActivity(act1);
      await mockRepo.addActivity(act2);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(
                () => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripActivitiesProvider
                .overrideWith((ref) => Stream.value([act1, act2])),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            welcomeTourCompletedProvider
                .overrideWith(() => WelcomeTourCompletedNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header map button should exist and have badge = 4 (Wake up + act1 + act2 + Sleep at)
      final headerMapBtn = find.byKey(const ValueKey('header_map_button'));
      expect(headerMapBtn, findsOneWidget);
      expect(find.text('4'), findsWidgets);

      // Tap header map button
      await tester.tap(headerMapBtn);
      await tester.pumpAndSettle();

      // DayRouteDirectionsDialog opens
      expect(find.byType(DayRouteDirectionsDialog), findsOneWidget);

      // Verify list has Wake-up, act1, act2, Sleep-at
      expect(find.descendant(of: find.byType(DayRouteDirectionsDialog), matching: find.textContaining('Wake up at:')), findsOneWidget);
      expect(find.descendant(of: find.byType(DayRouteDirectionsDialog), matching: find.text('National Museum')), findsOneWidget);
      expect(find.descendant(of: find.byType(DayRouteDirectionsDialog), matching: find.text('Lumphini Park')), findsOneWidget);
      expect(find.descendant(of: find.byType(DayRouteDirectionsDialog), matching: find.textContaining('Sleep at:')), findsOneWidget);

      // First stops are selected
      final firstCheckbox = find.byKey(const ValueKey('route_stop_checkbox_stop_wakeup'));
      expect(firstCheckbox, findsOneWidget);

      // Edit an activity's location field to show save icon
      final museumLocField = find.byKey(const ValueKey('route_stop_location_field_stop_act_act_museum'));
      expect(museumLocField, findsOneWidget);

      await tester.enterText(museumLocField, 'Bangkok National Museum Updated');
      await tester.pumpAndSettle();

      // Floppy disk save button appears
      final saveBtn = find.byKey(const ValueKey('save_route_location_stop_act_act_museum'));
      expect(saveBtn, findsOneWidget);

      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Check updated activity in repository
      final updatedActs = await mockRepo.getActivities(testTrip.id);
      final updatedMuseum = updatedActs.firstWhere((a) => a.id == act1.id);
      expect(updatedMuseum.location, equals('Bangkok National Museum Updated'));

      // Close dialog
      await tester.tap(find.byKey(const ValueKey('day_route_close_button')));
      await tester.pumpAndSettle();
      expect(find.byType(DayRouteDirectionsDialog), findsNothing);
    });

    // -------------------------------------------------------------------------
    // Requirement 3: Home Location Configuration & Moniker
    // -------------------------------------------------------------------------
    testWidgets('Req 3.1: Settings screen configures and saves Home Location',
        (tester) async {
      final fakeUser = _FakeUser();
      final fakeAuth = _FakeAuthService(fakeUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(fakeAuth),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to Home Location card
      final homeCard = find.byKey(const ValueKey('settings_home_location_card'));
      expect(homeCard, findsOneWidget);

      final homeField = find.byKey(const Key('home_location_text_field'));
      expect(homeField, findsOneWidget);

      await tester.enterText(homeField, '742 Evergreen Terrace, Springfield');
      await tester.pumpAndSettle();

      final saveHomeBtn = find.byKey(const Key('save_home_location_button'));
      expect(saveHomeBtn, findsOneWidget);
      await tester.tap(saveHomeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Home location saved successfully'), findsOneWidget);
    });

    testWidgets('Req 3.2: Create new trip prepopulates start & finish with Home',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          userTripsProvider.overrideWith((ref) => Stream.value([])),
          currentUserIdProvider.overrideWith((ref) => 'user_test_28'),
          authServiceProvider.overrideWithValue(_FakeAuthService(_FakeUser())),
          userHomeLocationProvider.overrideWith(() => UserHomeLocationNotifier()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(userHomeLocationProvider.notifier)
          .setHomeLocation('123 Elm St, Dallas, TX');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: TripDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Click Add Trip FAB
      final addTripBtn = find.byKey(const ValueKey('create_trip_fab'));
      expect(addTripBtn, findsOneWidget);
      await tester.tap(addTripBtn);
      await tester.pumpAndSettle();

      // In the create trip dialog, Starting Location and Finishing Location should be 'Home'
      final startingLocationField = find.widgetWithText(TextField, 'Home');
      expect(startingLocationField, findsWidgets);
    });

    testWidgets('Req 3.3 & 3.4: Home moniker formatting and expansion helpers',
        (tester) async {
      const homeAddress = '100 Main St, Seattle, WA';

      // Formatting for display: exact address displays as 'Home'
      expect(HomeLocationHelper.formatForDisplay(homeAddress, homeAddress), equals('Home'));
      expect(HomeLocationHelper.formatForDisplay('Home', homeAddress), equals('Home'));
      expect(HomeLocationHelper.formatForDisplay('Bangkok Hotel', homeAddress), equals('Bangkok Hotel'));

      // Resolving for directions: 'Home' expands to actual address
      expect(HomeLocationHelper.resolveLocationForDirections('Home', homeAddress), equals(homeAddress));
      expect(HomeLocationHelper.resolveLocationForDirections('Bangkok Hotel', homeAddress), equals('Bangkok Hotel'));
      expect(HomeLocationHelper.resolveLocationForDirections('home', homeAddress), equals(homeAddress));
    });

    // -------------------------------------------------------------------------
    // Requirement 4: Preserve Day Planner Scroll Position
    // -------------------------------------------------------------------------
    testWidgets('Req 4: Toggling header compact/expanded preserves scroll offset',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(
                () => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            welcomeTourCompletedProvider
                .overrideWith(() => WelcomeTourCompletedNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find scrollable
      final scrollViewFinder = find.byKey(const ValueKey('day_planner_timeline_scroll_view'));
      expect(scrollViewFinder, findsOneWidget);

      final scrollable = tester.state<ScrollableState>(find.descendant(
        of: scrollViewFinder,
        matching: find.byType(Scrollable),
      ));

      // Scroll to 300.0
      scrollable.position.jumpTo(300.0);
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, equals(300.0));

      // Toggle header to expanded mode via double-tap
      final headerGesture = find.byKey(const ValueKey('day_planner_header_double_tap_gesture'));
      await tester.tap(headerGesture);
      await tester.pumpAndSettle();

      // Scroll offset should still be 300.0
      expect(scrollable.position.pixels, equals(300.0));

      // Toggle back to compact mode
      await tester.tap(headerGesture);
      await tester.pumpAndSettle();

      // Scroll offset should still be 300.0
      expect(scrollable.position.pixels, equals(300.0));
    });

    // -------------------------------------------------------------------------
    // Requirement 5: Transport Activities Location Picker
    // -------------------------------------------------------------------------
    testWidgets('Req 5: Transport From/To location picker button opens LocationSelectionDialog',
        (tester) async {
      final stay1 = Stay(
        id: 'stay_marriott',
        tripId: testTrip.id,
        type: StayType.hotel,
        name: 'Bangkok Marriott Hotel',
        address: '199 Sukhumvit Soi 22, Bangkok',
        checkInDate: testDate,
        checkOutDate: testDate.add(const Duration(days: 3)),
      );

      final actTemple = Activity(
        id: 'act_temple_visit',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:00',
        endTime: '12:00',
        title: 'Temple of Dawn',
        location: '158 Thanon Wang Doem, Bangkok',
        category: ActivityCategory.attraction,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay1])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([actTemple])),
            userHomeLocationProvider.overrideWith(() => UserHomeLocationNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(
                initialDate: testDate,
                initialCategory: ActivityCategory.transport,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find "..." picker button for From location
      final fromPickerBtn = find.byKey(const ValueKey('transport_from_location_picker_button'));
      expect(fromPickerBtn, findsOneWidget);

      await tester.tap(fromPickerBtn);
      await tester.pumpAndSettle();

      // LocationSelectionDialog appears
      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      // Quick Selection for Home is available
      final quickHomeChip = find.byKey(const ValueKey('quick_select_home_chip'));
      expect(quickHomeChip, findsOneWidget);

      // Tap quick Home chip
      await tester.tap(quickHomeChip);
      await tester.pumpAndSettle();

      // Dialog closes and From field is populated with 'Home'
      expect(find.byType(LocationSelectionDialog), findsNothing);
      expect(find.widgetWithText(TextField, 'Home'), findsWidgets);

      // Find "..." picker button for To location
      final toPickerBtn = find.byKey(const ValueKey('transport_to_location_picker_button'));
      expect(toPickerBtn, findsOneWidget);

      await tester.tap(toPickerBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      // Select Stay from Stays tab
      final stayItem = find.byKey(ValueKey('location_picker_stay_${stay1.id}'));
      expect(stayItem, findsOneWidget);
      await tester.tap(stayItem);
      await tester.pumpAndSettle();

      // To field is populated with Stay address
      expect(find.text(stay1.address!), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 6: Any location field displays "..." location picker button
    // -------------------------------------------------------------------------
    testWidgets('Req 6: Standard activity location field displays "..." picker button and selects location',
        (tester) async {
      final stay1 = Stay(
        id: 'stay_marriott',
        tripId: testTrip.id,
        type: StayType.hotel,
        name: 'Bangkok Marriott Hotel',
        address: '199 Sukhumvit Soi 22, Bangkok',
        checkInDate: testDate,
        checkOutDate: testDate.add(const Duration(days: 3)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([stay1])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
            userHomeLocationProvider.overrideWith(() => UserHomeLocationNotifier()),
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

      final standardPickerBtn = find.byKey(const ValueKey('standard_location_picker_button'));
      expect(standardPickerBtn, findsOneWidget);

      await tester.tap(standardPickerBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      final stayItem = find.byKey(ValueKey('location_picker_stay_${stay1.id}'));
      expect(stayItem, findsOneWidget);
      await tester.tap(stayItem);
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsNothing);
      expect(find.widgetWithText(TextField, stay1.address!), findsOneWidget);
    });
  });
}
