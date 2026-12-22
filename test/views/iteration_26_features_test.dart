import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/common/user_account_button.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';

import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';

class _FakeActiveTripIdNotifier extends ActiveTripIdNotifier {
  final String? _initialId;
  _FakeActiveTripIdNotifier(this._initialId);

  @override
  String? build() => _initialId;
}

void main() {
  group('Iteration #26 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate = DateTime(2026, 11, 1);

    setUp(() async {
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter26',
        title: 'Japan Adventure',
        destination: 'Tokyo, Japan',
        startDate: testDate,
        endDate: DateTime(2026, 11, 5),
        ownerId: 'user_1',
        inviteCode: 'TYO-26',
        members: {'user_1': MemberRole.owner},
        dayLocations: {
          Trip.dateToKey(testDate): ['Tokyo'],
        },
        createdAt: DateTime(2026, 10, 1),
        updatedAt: DateTime(2026, 10, 1),
      );
      await mockRepo.createTrip(testTrip);
    });

    testWidgets(
        'Req 1: Day Planner displays 15-min activity adjacent to another activity without covering title',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Activity 1: 15-minute quick activity at 10:00 - 10:15
      final act1 = Activity(
        id: 'act_quick_15m',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:00',
        endTime: '10:15',
        title: 'Quick Matcha Tea',
        category: ActivityCategory.dining,
      );

      // Activity 2: Adjacent activity starting immediately at 10:15
      final act2 = Activity(
        id: 'act_adjacent_walk',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:15',
        endTime: '11:15',
        title: 'Garden Walking Tour',
        category: ActivityCategory.attraction,
      );

      await mockRepo.addActivity(act1);
      await mockRepo.addActivity(act2);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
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

      // Verify both activity titles are rendered and visible on screen
      expect(find.text('Quick Matcha Tea'), findsOneWidget);
      expect(find.text('Garden Walking Tour'), findsOneWidget);

      // Verify horizontal positions do not completely occlude each other
      final card1 = find.byKey(const ValueKey('activity_card_act_quick_15m'));
      final card2 = find.byKey(const ValueKey('activity_card_act_adjacent_walk'));
      expect(card1, findsOneWidget);
      expect(card2, findsOneWidget);

      final topLeft1 = tester.getTopLeft(card1);
      final topLeft2 = tester.getTopLeft(card2);

      // Visual lanes split or adjust positions so the 15-min title is not occluded
      expect(topLeft1.dx != topLeft2.dx, isTrue);
    });

    testWidgets(
        'Req 2: Top-level buttons order and no invite code on the header',
        (tester) async {
      // 1. Web / Desktop view
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: AppNavScaffold(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The code is in Invite people of the trip
      expect(find.text('TYO-26'), findsNothing);

      // Verify actions order
      // Since iteration 34, notes and offline are in the 3-dots menu and
      // settings is in the account menu.
      final menu = keyed('trip_header_more_menu');
      final accountBtn = find.byType(UserAccountButton);
      expect(menu, findsOneWidget);
      expect(accountBtn, findsOneWidget);
      // No dot that looks like something unread
      expect(find.descendant(of: menu, matching: find.byType(Badge)),
          findsNothing);
      expect(tester.getCenter(menu).dx < tester.getCenter(accountBtn).dx, isTrue,
          reason: 'The menu should be to the left of Account');

      // 2. Mobile view (share chip hidden)
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      expect(find.text('TYO-26'), findsNothing);
    });

    testWidgets(
        'Req 3: Adding activity in a new place prompts to add to Day locations, supports rejection',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Open AddActivitySheet for testDate (currently only has 'Tokyo' in dayLocations)
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(initialDate: testDate),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter activity title & location in Kamakura (a new city for this day)
      final titleField = keyed('activity_title_field');
      await tester.enterText(titleField, 'Great Buddha Visit');

      final locationField = keyed('location_field_0');
      await tester.enterText(locationField, 'Kotoku-in Temple, Kamakura');

      // Tap save button
      await tapKey(tester, 'save_item');

      // Verify dialog appears asking to add 'Kamakura'
      expect(find.text('Add Kamakura to Sunday?'), findsOneWidget);
      expect(find.textContaining('Kamakura'), findsWidgets);

      // The user declines
      final rejectBtn = find.text('No, thanks');
      expect(rejectBtn, findsOneWidget);
      await tester.tap(rejectBtn);
      await tester.pumpAndSettle();

      // Verify activity was saved but dayLocations was NOT changed
      final activities = await mockRepo.getActivities(testTrip.id);
      expect(activities.any((a) => a.title == 'Great Buddha Visit'), isTrue);

      final updatedTrip = await mockRepo.getTripById(testTrip.id);
      final dateKey = Trip.dateToKey(testDate);
      expect(updatedTrip?.dayLocations[dateKey], ['Tokyo']);
      expect(updatedTrip?.dayLocations[dateKey]?.contains('Kamakura'), isFalse);
    });

    testWidgets(
        'Req 3: Adding activity in a new place allows accepting into Day locations',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(initialDate: testDate),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter activity in Nikko
      final titleField = keyed('activity_title_field');
      await tester.enterText(titleField, 'Toshogu Shrine');

      final locationField = keyed('location_field_0');
      await tester.enterText(locationField, 'Nikko Toshogu, Nikko');

      await tapKey(tester, 'save_item');

      // Verify dialog appears
      expect(find.text('Add Nikko to Sunday?'), findsOneWidget);

      final acceptBtn = find.text('Add Nikko');
      expect(acceptBtn, findsOneWidget);
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      // Verify 'Nikko' was added to dayLocations
      final updatedTrip = await mockRepo.getTripById(testTrip.id);
      final dateKey = Trip.dateToKey(testDate);
      expect(updatedTrip?.dayLocations[dateKey], contains('Nikko'));
    });

    testWidgets(
        'Req 4: Day Planner mobile drag & resize handles require hold gesture',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final act = Activity(
        id: 'act_drag_test',
        tripId: testTrip.id,
        date: testDate,
        startTime: '10:00',
        endTime: '11:00',
        title: 'Shinjuku Walk',
        category: ActivityCategory.attraction,
      );
      await mockRepo.addActivity(act);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // On a phone the whole card moves after a hold, so that scrolling is safe
      final draggable = find.byKey(const ValueKey('activity_draggable_act_drag_test'));
      expect(draggable, findsOneWidget);
      expect(tester.widget<LongPressDraggable<Activity>>(draggable).delay,
          greaterThanOrEqualTo(const Duration(milliseconds: 500)));

      // Resize handle at bottom of activity card is present
      final resizeHandle = find.byKey(const ValueKey('activity_resize_handle_act_drag_test'));
      expect(resizeHandle, findsOneWidget);
    });

    testWidgets('Req 6: the header opens with where the day starts and ends',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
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

      // Lower while the plans need the room, open at the top of the day
      expect(find.text('Wake up').hitTestable(), findsNothing);
      final hours = keyed('day_planner_timeline_scroll_view');
      for (var i = 0; i < 5; i++) {
        await tester.drag(hours, const Offset(0, 400));
        await tester.pumpAndSettle();
      }
      expect(find.text('Wake up'), findsOneWidget);
      expect(find.text('Sleep at'), findsOneWidget);
      expect(keyed('day_open_itinerary'), findsOneWidget);
    });

    testWidgets(
        'Req 7: Trips has the actions of a trip on its card',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(mockRepo),
            userTripsProvider.overrideWith((ref) => Stream.value([testTrip])),
            currentUserIdProvider.overrideWith((ref) => 'user_1'),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TripDashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();


      // Action icons on the card do not overflow and are present
      await tapKey(tester, 'trip_card_actions_${testTrip.id}');
      expect(keyed('trip_invite_${testTrip.id}'), findsOneWidget);
      for (final action in [
        'Trip details & notes',
        'Save for offline',
        'Delete trip',
      ]) {
        expect(find.text(action), findsOneWidget, reason: action);
      }
    });

    testWidgets(
        'Req 8: Edit Activity dialog has single-line Category dropdown on mobile and Day Planner navigation button',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final editAct = Activity(
        id: 'act_edit_test',
        tripId: testTrip.id,
        date: testDate,
        startTime: '14:30',
        endTime: '15:30',
        title: 'Afternoon Tea',
        category: ActivityCategory.dining,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(() => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
            canEditActiveTripProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddActivitySheet(
                activityToEdit: editAct,
                initialDate: testDate,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mobile single-line category dropdown is rendered instead of multiple chip rows
      final dropdownFinder = find.byKey(const ValueKey('activity_category_dropdown_ActivityCategory.dining'));
      expect(dropdownFinder, findsOneWidget);
      expect(find.byKey(const ValueKey('activity_category_chips')), findsNothing);

      // Day Planner navigation button is rendered
      final navBtnFinder = find.byKey(const ValueKey('navigate_to_day_planner_button'));
      expect(navBtnFinder, findsOneWidget);
    });
  });
}
