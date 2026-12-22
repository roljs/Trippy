import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/activity_directions_dialog.dart';
import 'package:trippy/views/common/location_selection_dialog.dart';
import 'package:trippy/views/day_planner/widgets/day_route_directions_dialog.dart';
import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';

class _MockTripRepository implements TripRepository {
  final Map<String, List<Activity>> _activities = {};

  @override
  Future<List<Activity>> getActivities(String tripId) async =>
      _activities[tripId] ?? [];

  @override
  Future<void> addActivity(Activity activity) async {
    _activities.putIfAbsent(activity.tripId, () => []).add(activity);
  }

  @override
  Future<void> updateActivity(Activity activity) async {
    final list = _activities[activity.tripId];
    if (list != null) {
      final idx = list.indexWhere((a) => a.id == activity.id);
      if (idx != -1) list[idx] = activity;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final testTrip = Trip(
    id: 'trip_kyoto',
    title: 'Kyoto Journey',
    destination: 'Kyoto, Japan',
    startDate: DateTime(2026, 4, 1),
    endDate: DateTime(2026, 4, 5),
    startLocation: 'Kyoto Station',
    endLocation: 'Kyoto Station',
    ownerId: 'user_1',
    inviteCode: 'KYOTO33',
    members: const {'user_1': MemberRole.owner},
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  final testDate = DateTime(2026, 4, 2);

  group('Iteration #33 Requirements Tests', () {
    late _MockTripRepository mockRepo;

    setUp(() {
      mockRepo = _MockTripRepository();
    });

    // -------------------------------------------------------------------------
    // Requirement 1: Day Route Directions transport pre-selection & toggle
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 1: DayRouteDirectionsDialog hides Transport stops by default, avoids preselection, and toggle reveals them unselected',
        (tester) async {
      final transportAct = Activity(
        id: 'trans_train',
        tripId: testTrip.id,
        date: testDate,
        startTime: '09:00',
        endTime: '09:30',
        title: 'Hankyu Train',
        category: ActivityCategory.transport,
        fromLocation: 'Kyoto Station',
        toLocation: 'Arashiyama',
      );

      final templeAct = Activity(
        id: 'act_tenryuji',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:00',
        endTime: '11:30',
        title: 'Tenryu-ji Temple',
        category: ActivityCategory.attraction,
        location: 'Tenryuji, Arashiyama',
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
                      date: testDate,
                      dayNumber: 2,
                      wakeUpTitle: 'Hotel Granvia',
                      wakeUpLocation: 'Kyoto Station',
                      sleepAtTitle: 'Hotel Granvia',
                      sleepAtLocation: 'Kyoto Station',
                      dayActivities: [transportAct, templeAct],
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

      // By default: Transport activities must be HIDDEN!
      expect(find.text('Hankyu Train (1/2)'), findsNothing);
      expect(find.text('Hankyu Train (2/2)'), findsNothing);
      expect(find.text('Wake up at: Hotel Granvia'), findsOneWidget);
      expect(find.text('Tenryu-ji Temple'), findsOneWidget);
      expect(find.text('Sleep at: Hotel Granvia'), findsOneWidget);

      // Verify toggle is visible and defaulted to false
      final toggleFinder =
          find.byKey(const ValueKey('day_route_show_transport_toggle'));
      expect(toggleFinder, findsOneWidget);
      final switchWidget = tester.widget<Switch>(toggleFinder);
      expect(switchWidget.value, isFalse);

      // Toggle switch to show transport activities
      await tapKey(tester, 'day_route_show_transport_toggle');

      // Now transport stops are shown!
      expect(find.text('Hankyu Train (1/2)'), findsOneWidget);
      expect(find.text('Hankyu Train (2/2)'), findsOneWidget);

      // Requirement 1: Transport stops must NOT be preselected!
      final transFromCheckbox = routeStopChosen(tester, 'stop_act_trans_train_0');
      final transToCheckbox = routeStopChosen(tester, 'stop_act_trans_train_1');
      expect(transFromCheckbox, isFalse);
      expect(transToCheckbox, isFalse);

      // Non-transport stops are pre-selected
      final wakeUpCheckbox = routeStopChosen(tester, 'stop_wakeup');
      final templeCheckbox = routeStopChosen(tester, 'stop_act_act_tenryuji');
      expect(wakeUpCheckbox, isTrue);
      expect(templeCheckbox, isTrue);
    });

    // -------------------------------------------------------------------------
    // Requirement 2: Optimize Day Route Directions dialog for mobile UI
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 2: DayRouteDirectionsDialog mobile UI uses the whole width and numbers the stops',
        (tester) async {
      // Simulate mobile screen
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final act = Activity(
        id: 'act_kinkaku',
        tripId: testTrip.id,
        date: testDate,
        startTime: '13:00',
        endTime: '14:30',
        title: 'Kinkaku-ji Golden Pavilion',
        category: ActivityCategory.attraction,
        location: 'Kinkakujicho, Kyoto',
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
                      date: testDate,
                      dayNumber: 2,
                      wakeUpTitle: 'Hotel Granvia',
                      wakeUpLocation: 'Kyoto Station',
                      sleepAtTitle: 'Hotel Granvia',
                      sleepAtLocation: 'Kyoto Station',
                      dayActivities: [act],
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

      expect(find.text('Open in Google Maps'), findsOneWidget);

      // A sheet as wide as the phone, the stops are numbered
      expect(tester.getSize(keyed('day_route_directions_dialog')).width, 390);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Kinkaku-ji Golden Pavilion'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Requirement 3: Get Directions dialog mobile UI optimizations
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 3: ActivityDirectionsDialog has no textbox prefix icons, no old to menu, and mobile width',
        (tester) async {
      // Simulate mobile screen
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final act = Activity(
        id: 'act_fushimi',
        tripId: testTrip.id,
        date: testDate,
        startTime: '08:00',
        endTime: '10:00',
        title: 'Fushimi Inari Shrine',
        category: ActivityCategory.attraction,
        location: 'Fushimi Ward, Kyoto',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripProvider.overrideWith((ref) => testTrip),
            activeTripStaysProvider.overrideWith((ref) => Stream.value([])),
            activeTripFlightsProvider.overrideWith((ref) => Stream.value([])),
            activeTripActivitiesProvider.overrideWith((ref) => Stream.value([act])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      ActivityDirectionsDialog.openDirectionsForActivity(
                        context: context,
                        activity: act,
                        dayActivities: [act],
                        configuredHomeAddress: null,
                      );
                    },
                    child: const Text('Open Get Directions'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Get Directions'));
      await tester.pumpAndSettle();

      expect(find.text('Open in Maps'), findsOneWidget);
      final dialog = tester.getRect(find.descendant(
          of: keyed('activity_directions_dialog'),
          matching: find.byType(Material)).first);
      expect(dialog.width, greaterThan(300));

      // Old "Select Activity as To Location" popup menu is REMOVED
      expect(find.byKey(const ValueKey('directions_to_activity_menu')),
          findsNothing);

      // The "..." picker button is present on both From and To
      expect(find.byKey(const ValueKey('directions_from_location_picker_button')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('directions_to_location_picker_button')),
          findsOneWidget);

      // Prefix icons inside location text boxes are REMOVED
      final fromTextField = tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey('directions_from_field')),
        matching: find.byType(TextField),
      ));
      final toTextField = tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey('directions_to_field')),
        matching: find.byType(TextField),
      ));
      expect(fromTextField.decoration?.prefixIcon, isNull);
      expect(toTextField.decoration?.prefixIcon, isNull);
    });

    // -------------------------------------------------------------------------
    // Requirement 4: LocationSelectionDialog mobile UI optimizations
    // -------------------------------------------------------------------------
    testWidgets(
        'Req 4: LocationSelectionDialog has room for all kinds on a phone, without chevrons',
        (tester) async {
      // Simulate mobile screen
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final stay = Stay(
        id: 'stay_kyoto_inn',
        tripId: testTrip.id,
        name: 'Kyoto Ryokan Inn',
        type: StayType.hotel,
        address: 'Higashiyama, Kyoto',
        checkInDate: DateTime(2026, 4, 1),
        checkOutDate: DateTime(2026, 4, 5),
      );

      final act = Activity(
        id: 'act_gion',
        tripId: testTrip.id,
        date: testDate,
        startTime: '18:00',
        endTime: '20:00',
        title: 'Gion Evening Walk',
        location: 'Gion, Kyoto',
        category: ActivityCategory.attraction,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    LocationSelectionDialog.show(
                      context: context,
                      stays: [stay],
                      dayActivities: [act],
                      initialDate: testDate,
                    );
                  },
                  child: const Text('Open Location Picker'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Location Picker'));
      await tester.pumpAndSettle();

      expect(find.byType(LocationSelectionDialog), findsOneWidget);

      expect(tester.getSize(keyed('location_selection_dialog')).width, 390);
      for (final kind in ['Stays', 'Activities', 'Airports', 'Rides']) {
        final label = tester.renderObject<RenderParagraph>(find.text(kind));
        expect(label.didExceedMaxLines, isFalse, reason: kind);
      }

      // Trailing chevron right icons are removed from rows
      // Verify Home item has no chevron_right_rounded
      final homeItem = find.byKey(const ValueKey('quick_select_home_chip'));
      expect(homeItem, findsOneWidget);
      expect(
          find.descendant(
              of: homeItem,
              matching: find.byIcon(Icons.chevron_right_rounded)),
          findsNothing);

      // Verify Stay tile has no trailing chevron_right_rounded
      final stayTile =
          find.byKey(const ValueKey('location_picker_stay_stay_kyoto_inn'));
      expect(stayTile, findsOneWidget);
      expect(
          find.descendant(
              of: stayTile,
              matching: find.byIcon(Icons.chevron_right_rounded)),
          findsNothing);
    });
  });
}
