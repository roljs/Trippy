import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/services/auth/auth_service.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/attractions/attractions_view.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';
import 'package:trippy/views/flights/flights_view.dart';
import 'package:trippy/views/logistics/logistics_view.dart';
import 'package:trippy/views/settings/settings_screen.dart';
import 'package:trippy/views/stays/stays_view.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'user_34';
  @override
  String? get email => 'user34@example.com';
  @override
  String? get displayName => 'User 34';
  @override
  bool get isAnonymous => false;
  @override
  String? get photoURL => null;
}

class _FakeAuthService extends Fake implements AuthService {
  final User? _user;
  _FakeAuthService([this._user]);

  @override
  User? get currentUser => _user;

  @override
  Stream<User?> get authStateChanges => Stream.value(_user);
}

class _FakeNavTabIndexNotifier extends NavTabIndexNotifier {
  @override
  int build() => 1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testTrip = Trip(
    id: 'trip_iter_34',
    title: 'Tokyo & Kyoto 2026',
    destination: 'Japan',
    startDate: DateTime(2026, 5, 1),
    endDate: DateTime(2026, 5, 6),
    startLocation: 'Haneda Airport (HND)',
    endLocation: 'Narita Airport (NRT)',
    ownerId: 'user_34',
    inviteCode: 'TRIP34',
    members: const {'user_34': MemberRole.owner},
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  group('Iteration #34 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late _FakeAuthService fakeAuth;

    setUp(() async {
      mockRepo = MockTripRepository();
      fakeAuth = _FakeAuthService(_FakeUser());
      await mockRepo.createTrip(testTrip);
      PackageInfo.setMockInitialValues(
        appName: 'Trippy',
        packageName: 'com.trippy.travel',
        version: '1.0.1',
        buildNumber: '20',
        buildSignature: '',
      );
    });

    testWidgets('Req 1.1: LogisticsView header removes ITINERARY title and chevron arrows, right-aligns icons', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          activeTripProvider.overrideWithValue(testTrip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: LogisticsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // "Itinerary" or "ITINERARY" title text is removed from header
      expect(find.text('ITINERARY'), findsNothing);
      expect(find.text('Itinerary'), findsNothing);

      // Left and right chevron arrow icons are removed
      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);

      // Day picker dropdown is present (mobile shows "Day 1")
      expect(find.text('Day 1'), findsOneWidget);

      // The 4 view mode icons are present
      expect(find.byIcon(Icons.view_week_rounded), findsOneWidget); // Full View
      expect(find.byIcon(Icons.table_rows_rounded), findsOneWidget); // Compact View
      expect(find.byIcon(Icons.map_rounded), findsOneWidget); // Map View
      expect(find.byIcon(Icons.calendar_month_rounded), findsOneWidget); // Calendar View
    });

    testWidgets('Req 1.2: AppNavScaffold top header consolidates Edit Details and Offline mode into 3-dots and removes Settings', (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          authServiceProvider.overrideWithValue(fakeAuth),
          navTabIndexProvider.overrideWith(_FakeNavTabIndexNotifier.new),
          activeTripProvider.overrideWithValue(testTrip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AppNavScaffold(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top app bar has the 3-dots general menu button
      final moreMenu = find.byKey(const ValueKey('trip_header_more_menu'));
      expect(moreMenu, findsOneWidget);

      // Settings icon is NOT in the header bar
      expect(find.byKey(const ValueKey('trip_header_settings_button')), findsNothing);

      // Tap 3-dots menu to verify options
      await tester.tap(moreMenu);
      await tester.pumpAndSettle();

      expect(find.text('Trip Details & Notes'), findsOneWidget);
      expect(find.text('Offline Travel Mode'), findsOneWidget);
    });

    testWidgets('Req 1.3 & Req 4: AttractionsView replaces Stay label with icon badge and removes Done checkboxes', (tester) async {
      final attractionActivity = Activity(
        id: 'act_stay_1',
        tripId: testTrip.id,
        date: DateTime(2026, 5, 1),
        startTime: '15:00',
        title: 'Visit Rooftop Garden',
        category: ActivityCategory.attraction,
        stayId: 'stay_1',
      );

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          activeTripProvider.overrideWithValue(testTrip),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([attractionActivity])),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([
            Stay(
              id: 'stay_1',
              tripId: testTrip.id,
              name: 'Hotel Gracery Shinjuku',
              type: StayType.hotel,
              checkInDate: DateTime(2026, 5, 1),
              checkOutDate: DateTime(2026, 5, 5),
            )
          ])),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: AttractionsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Checkboxes for marking "Done" are removed
      expect(find.byType(Checkbox), findsNothing);

      // Category icon container is present
      expect(find.byIcon(Icons.account_balance_rounded), findsWidgets);

      // Stay icon-only badge is present
      expect(find.byIcon(Icons.hotel_rounded), findsWidgets);

      // Activity title is rendered
      expect(find.text('Visit Rooftop Garden'), findsOneWidget);
    });

    testWidgets('Req 1.4 & Req 6: TripDashboardScreen consolidates Import/Join into 3-dots and aligns action buttons on bottom row', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          authServiceProvider.overrideWithValue(fakeAuth),
          activeTripProvider.overrideWithValue(testTrip),
          userTripsProvider.overrideWith((ref) => Stream.value([testTrip])),
          canEditActiveTripProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: TripDashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dashboard app bar has 3-dots popup menu
      final dashMenu = find.byKey(const ValueKey('dashboard_more_menu'));
      expect(dashMenu, findsOneWidget);

      // Top bar Settings icon is removed
      expect(find.byKey(const ValueKey('dashboard_settings_button')), findsNothing);

      // Tap 3-dots popup menu to verify Import Trip and Join a Trip options
      await tester.tap(dashMenu);
      await tester.pumpAndSettle();

      expect(find.text('Import Trip(s) from JSON'), findsOneWidget);
      expect(find.text('Join a Trip'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // Dismiss menu
      await tester.pumpAndSettle();

      // Verify Trip Card action buttons row exists
      expect(find.byKey(ValueKey('trip_card_actions_${testTrip.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('trip_edit_btn_${testTrip.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('trip_delete_btn_${testTrip.id}')), findsOneWidget);
    });

    testWidgets('Req 2 & Req 3: AddActivitySheet has 6 collapsible sections and Notes & Tips fullscreen toggle', (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          activeTripProvider.overrideWithValue(testTrip),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify the section headers are present
      expect(find.byKey(const ValueKey('section_header_category')), findsOneWidget);
      expect(find.byKey(const ValueKey('section_header_date_time')), findsOneWidget);
      expect(find.byKey(const ValueKey('section_header_locations')), findsOneWidget);
      expect(find.byKey(const ValueKey('section_header_booking_status')), findsOneWidget);

      // Scroll down to reveal the Notes and Tips section
      final scrollView = find.byKey(const ValueKey('add_activity_sheet_scroll_view'));
      await tester.drag(scrollView, const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('section_header_notes')), findsOneWidget);
      // Links and attachments moved to the Docs & Links tab
      expect(find.byKey(const ValueKey('sheet_tab_docs')), findsOneWidget);

      // 2. Verify Req 2: Subtle toggle on top right of Notes and Tips section
      final fullscreenToggle = find.byKey(const ValueKey('notes_fullscreen_toggle'));
      expect(fullscreenToggle, findsOneWidget);

      // Tap subtle toggle to expand to full screen
      await tester.tap(fullscreenToggle);
      await tester.pumpAndSettle();

      // In fullscreen view, the full-screen text field and restore button appear
      expect(find.byKey(const ValueKey('activity_notes_fullscreen_textfield')), findsOneWidget);
      final restoreBtn = find.byKey(const ValueKey('notes_restore_button'));
      expect(restoreBtn, findsOneWidget);

      // Tap restore button to restore back to normal view
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();

      // Verify back in normal view with normal notes text field
      expect(find.byKey(const ValueKey('activity_notes_textfield')), findsOneWidget);

      // Scroll back up to the top
      await tester.drag(find.byKey(const ValueKey('add_activity_sheet_scroll_view')), const Offset(0, 600));
      await tester.pumpAndSettle();

      final categoryHeader = find.byKey(const ValueKey('section_header_category'));
      expect(categoryHeader, findsOneWidget);

      // 3. Test expand/collapse toggle of a section
      // Category dropdown is visible
      expect(find.byKey(const ValueKey('activity_category_dropdown_ActivityCategory.attraction')), findsOneWidget);

      // Tap Category section header to collapse
      await tester.tap(categoryHeader);
      await tester.pumpAndSettle();

      // Category dropdown is collapsed/hidden
      expect(find.byKey(const ValueKey('activity_category_dropdown_ActivityCategory.attraction')), findsNothing);

      // Tap Category section header again to expand
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(categoryHeader);
      await tester.pumpAndSettle();

      // Category dropdown is visible again
      expect(find.byKey(const ValueKey('activity_category_dropdown_ActivityCategory.attraction')), findsOneWidget);
    });

    testWidgets('Req 5: SettingsScreen displays dynamic app version from PackageInfo', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          authServiceProvider.overrideWithValue(fakeAuth),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final appInfoCard = find.byKey(const ValueKey('settings_app_info_card'));
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(appInfoCard, findsOneWidget);

      // Should display mock version v1.0.1+20
      expect(find.text('v1.0.1+20'), findsOneWidget);
    });

    testWidgets('Req 7: FlightsView detail badges copy to clipboard and show snackbar', (tester) async {
      final flight = Flight(
        id: 'flight_1',
        tripId: testTrip.id,
        flightNumber: 'NH802',
        airline: 'ANA',
        departureAirport: 'Narita (NRT)',
        arrivalAirport: 'Bangkok (BKK)',
        departureTime: DateTime(2026, 5, 2, 10, 0),
        arrivalTime: DateTime(2026, 5, 2, 14, 30),
        terminal: 'T1',
        gate: '42B',
        seat: '12A',
        bookingRef: 'CONF-8821',
      );

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          activeTripProvider.overrideWithValue(testTrip),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([flight])),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: FlightsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify detail badges are rendered
      expect(find.byKey(const ValueKey('flight_detail_badge_Terminal_T1')), findsOneWidget);
      expect(find.byKey(const ValueKey('flight_detail_badge_Gate_42B')), findsOneWidget);
      expect(find.byKey(const ValueKey('flight_detail_badge_Seat_12A')), findsOneWidget);
      expect(find.byKey(const ValueKey('flight_detail_badge_Booking Ref_CONF-8821')), findsOneWidget);

      // Tap Gate badge to copy
      await tester.tap(find.byKey(const ValueKey('flight_detail_badge_Gate_42B')));
      await tester.pumpAndSettle();

      // Verify copied snackbar appears
      expect(find.text('Gate copied: 42B'), findsOneWidget);
    });

    testWidgets('Req 8: StaysView unlink button unlinks linked activity', (tester) async {
      final linkedActivity = Activity(
        id: 'act_linked_stay',
        tripId: testTrip.id,
        date: DateTime(2026, 5, 2),
        startTime: '10:00',
        title: 'Spa Treatment',
        category: ActivityCategory.attraction,
        stayId: 'stay_hotel_1',
      );

      final stay = Stay(
        id: 'stay_hotel_1',
        tripId: testTrip.id,
        name: 'The Peninsula Tokyo',
        type: StayType.hotel,
        checkInDate: DateTime(2026, 5, 1),
        checkOutDate: DateTime(2026, 5, 4),
        linkedActivityIds: [linkedActivity.id],
      );

      await mockRepo.addActivity(linkedActivity);
      await mockRepo.addStay(stay);

      final container = ProviderContainer(
        overrides: [
          tripRepositoryProvider.overrideWithValue(mockRepo),
          activeTripProvider.overrideWithValue(testTrip),
          canEditActiveTripProvider.overrideWithValue(true),
          activeTripStaysProvider.overrideWith((ref) => Stream.value([stay])),
          sortedActiveTripStaysProvider.overrideWith((ref) => AsyncValue.data([stay])),
          activeTripActivitiesProvider.overrideWith((ref) => Stream.value([linkedActivity])),
          activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: StaysView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Linked activity is displayed under stay
      expect(find.text('Spa Treatment'), findsOneWidget);

      // Tap unlink button
      final unlinkBtn = find.byKey(ValueKey('unlink_activity_${linkedActivity.id}'));
      expect(unlinkBtn, findsOneWidget);
      await tester.tap(unlinkBtn);
      await tester.pumpAndSettle();

      // Check updated activity in repo has stayId cleared
      final updatedActs = await mockRepo.getActivities(testTrip.id);
      final unlinkedAct = updatedActs.firstWhere((a) => a.id == linkedActivity.id);
      expect(unlinkedAct.stayId, isNull);
    });
  });
}
