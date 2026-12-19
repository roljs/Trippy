import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/day_planner/widgets/day_route_directions_dialog.dart';
import 'package:trippy/views/settings/settings_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:trippy/services/auth/auth_service.dart';

class _FakeUser extends Fake implements User {
  @override
  final String uid = 'user_test_29';
  @override
  final String email = 'user29@example.com';
  @override
  final String? displayName = 'Test User 29';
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
  group('Iteration #29 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate = DateTime(2026, 11, 1);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter29',
        title: 'Phuket Getaway',
        destination: 'Phuket, Thailand',
        startDate: testDate,
        endDate: DateTime(2026, 11, 5),
        startLocation: 'Phuket International Airport (HKT)',
        endLocation: 'Phuket International Airport (HKT)',
        ownerId: 'user_test_29',
        inviteCode: 'TRIP29',
        members: {'user_test_29': MemberRole.owner},
        dayLocations: {
          Trip.dateToKey(testDate): ['Phuket'],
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
    // Requirement 1: Day Route Directions Dialog Consecutive Location Filter
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1: Only preselects first stop among consecutive stops with same location',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Sequence of activities:
      // Stop 0: Wake up at "Kata Beach Resort"
      // Stop 1: Act 1 at "Kata Beach Resort" (same as Wake up) -> NOT preselected
      // Stop 2: Act 2 at "Kata Beach Resort" (consecutive same) -> NOT preselected
      // Stop 3: Act 3 at "Big Buddha" (different location) -> PRESELECTED
      // Stop 4: Act 4 at "Big Buddha" (consecutive same) -> NOT preselected
      // Stop 5: Act 5 at "Kata Beach Resort" (different from Big Buddha) -> PRESELECTED
      // Stop 6: Act 6 at "Kata Beach Resort" (consecutive same) -> NOT preselected
      // Stop 7: Sleep at "Kata Beach Resort" (consecutive same) -> NOT preselected

      final act1 = Activity(
        id: 'act_breakfast',
        tripId: testTrip.id,
        date: testDate,
        startTime: '08:00',
        endTime: '09:00',
        title: 'Breakfast Buffet',
        location: 'Kata Beach Resort',
        category: ActivityCategory.dining,
      );
      final act2 = Activity(
        id: 'act_pool',
        tripId: testTrip.id,
        date: testDate,
        startTime: '09:30',
        endTime: '11:00',
        title: 'Morning Pool Swim',
        location: 'Kata Beach Resort',
        category: ActivityCategory.entertainment,
      );
      final act3 = Activity(
        id: 'act_buddha_tour',
        tripId: testTrip.id,
        date: testDate,
        startTime: '11:30',
        endTime: '13:00',
        title: 'Big Buddha Visit',
        location: 'Big Buddha, Karon',
        category: ActivityCategory.attraction,
      );
      final act4 = Activity(
        id: 'act_buddha_photo',
        tripId: testTrip.id,
        date: testDate,
        startTime: '13:00',
        endTime: '13:30',
        title: 'Big Buddha Viewpoint Photos',
        location: 'Big Buddha, Karon',
        category: ActivityCategory.attraction,
      );
      final act5 = Activity(
        id: 'act_dinner',
        tripId: testTrip.id,
        date: testDate,
        startTime: '19:00',
        endTime: '20:30',
        title: 'Seaside Dinner',
        location: 'Kata Beach Resort',
        category: ActivityCategory.dining,
      );
      final act6 = Activity(
        id: 'act_nightcap',
        tripId: testTrip.id,
        date: testDate,
        startTime: '21:00',
        endTime: '22:00',
        title: 'Lounge Drink',
        location: 'Kata Beach Resort',
        category: ActivityCategory.entertainment,
      );

      final dayActivities = [act1, act2, act3, act4, act5, act6];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DayRouteDirectionsDialog(
              trip: testTrip,
              date: testDate,
              dayNumber: 1,
              wakeUpTitle: 'Kata Beach Resort',
              wakeUpLocation: 'Kata Beach Resort',
              sleepAtTitle: 'Kata Beach Resort',
              sleepAtLocation: 'Kata Beach Resort',
              dayActivities: dayActivities,
              repo: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Checkbox helper finder
      Future<bool> isCheckboxChecked(String stopId) async {
        final checkboxFinder =
            find.byKey(ValueKey('route_stop_checkbox_$stopId'));
        if (checkboxFinder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            checkboxFinder,
            100,
            scrollable: find.byType(Scrollable).first,
          );
        }
        expect(checkboxFinder, findsOneWidget);
        final checkbox = tester.widget<Checkbox>(checkboxFinder);
        return checkbox.value == true;
      }

      // Stop 0: Wake up at Kata Beach Resort -> PRESELECTED
      expect(await isCheckboxChecked('stop_wakeup'), isTrue);

      // Stop 1: Act 1 (Kata Beach Resort) -> NOT preselected
      expect(await isCheckboxChecked('stop_act_act_breakfast'), isFalse);

      // Stop 2: Act 2 (Kata Beach Resort) -> NOT preselected
      expect(await isCheckboxChecked('stop_act_act_pool'), isFalse);

      // Stop 3: Act 3 (Big Buddha) -> PRESELECTED
      expect(await isCheckboxChecked('stop_act_act_buddha_tour'), isTrue);

      // Stop 4: Act 4 (Big Buddha) -> NOT preselected
      expect(await isCheckboxChecked('stop_act_act_buddha_photo'), isFalse);

      // Stop 5: Act 5 (Kata Beach Resort) -> PRESELECTED (different from Big Buddha)
      expect(await isCheckboxChecked('stop_act_act_dinner'), isTrue);

      // Stop 6: Act 6 (Kata Beach Resort) -> NOT preselected
      expect(await isCheckboxChecked('stop_act_act_nightcap'), isFalse);

      // Stop 7: Sleep at (Kata Beach Resort) -> NOT preselected
      expect(await isCheckboxChecked('stop_sleepat'), isFalse);

      // Header summary should show: (3/10 selected)
      expect(find.textContaining('3/10 selected'), findsOneWidget);

      // User can still manually toggle any unchecked stop
      final sleepAtCheckbox = find.byKey(const ValueKey('route_stop_checkbox_stop_sleepat'));
      if (sleepAtCheckbox.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          sleepAtCheckbox,
          100,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.tap(sleepAtCheckbox);
      await tester.pumpAndSettle();
      expect(await isCheckboxChecked('stop_sleepat'), isTrue);
      expect(find.textContaining('4/10 selected'), findsOneWidget);
    });

    testWidgets('Req 1: Preselects up to a maximum of 10 distinct locations',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Create 12 activities all with distinct locations
      final activities = List.generate(
        12,
        (i) => Activity(
          id: 'act_$i',
          tripId: testTrip.id,
          date: testDate,
          startTime: '${(8 + i).toString().padLeft(2, '0')}:00',
          endTime: '${(9 + i).toString().padLeft(2, '0')}:00',
          title: 'Activity $i',
          location: 'Location $i',
          category: ActivityCategory.attraction,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DayRouteDirectionsDialog(
              trip: testTrip,
              date: testDate,
              dayNumber: 1,
              wakeUpTitle: 'Hotel 0',
              wakeUpLocation: 'Location Wakeup',
              sleepAtTitle: 'Hotel 13',
              sleepAtLocation: 'Location Sleep',
              dayActivities: activities,
              repo: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Total stops = 1 (Wake up) + 12 (acts) + 1 (Sleep at) = 14 stops
      // Only first 10 distinct locations should be preselected
      expect(find.textContaining('10/10 selected'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 2: Settings Screen Save Home Location Button Visibility
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 2: Save Home Location button is hidden if no changes have been made',
        (tester) async {
      final fakeUser = _FakeUser();
      final fakeAuth = _FakeAuthService(fakeUser);

      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          tripRepositoryProvider.overrideWithValue(mockRepo),
          userHomeLocationProvider.overrideWith(() => UserHomeLocationNotifier()),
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

      final homeField = find.byKey(const Key('home_location_text_field'));
      expect(homeField, findsOneWidget);

      final saveHomeBtn = find.byKey(const Key('save_home_location_button'));

      // 1. Initially when no home location is configured, Save button is HIDDEN
      expect(saveHomeBtn, findsNothing);

      // 2. Type text -> Save button becomes VISIBLE
      await tester.enterText(homeField, '123 Main St, Seattle, WA');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_home_location_button')), findsOneWidget);

      // 3. Clear text back to empty -> changes reverted -> Save button becomes HIDDEN
      await tester.enterText(homeField, '');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_home_location_button')), findsNothing);

      // 4. Type address and tap Save -> button becomes HIDDEN after save
      await tester.enterText(homeField, '742 Evergreen Terrace, Springfield');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_home_location_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('save_home_location_button')));
      await tester.pumpAndSettle();

      // Verify snackbar and state
      expect(find.text('Home location saved successfully'), findsOneWidget);
      expect(container.read(userHomeLocationProvider), equals('742 Evergreen Terrace, Springfield'));

      // After save, since text matches current saved Home Location, button is HIDDEN
      expect(find.byKey(const Key('save_home_location_button')), findsNothing);

      // 5. Modify text slightly -> Save button reappears
      await tester.enterText(homeField, '742 Evergreen Terrace, Springfield, OR');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_home_location_button')), findsOneWidget);

      // 6. Revert back to saved address -> Save button disappears again
      await tester.enterText(homeField, '742 Evergreen Terrace, Springfield');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_home_location_button')), findsNothing);

      // 7. Clear button exists and clears location
      final clearBtn = find.byKey(const Key('clear_home_location_button'));
      expect(clearBtn, findsOneWidget);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      expect(find.text('Home location cleared'), findsOneWidget);
      expect(container.read(userHomeLocationProvider), isNull);
      expect(find.byKey(const Key('save_home_location_button')), findsNothing);
    });
  });
}
