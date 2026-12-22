import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/member_role.dart';
import 'package:trippy/models/trip.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/onboarding/guided_tour.dart';
import 'package:trippy/views/settings/settings_screen.dart';

import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart' show tapKey;

void main() {
  group('Iteration #27 Requirements Tests', () {
    final day = DateTime(2026, 11, 1);
    final trip = Trip(
      id: 'trip_iter27',
      title: 'Portugal Explorer',
      destination: 'Lisbon, Portugal',
      startDate: day,
      endDate: DateTime(2026, 11, 5),
      ownerId: 'user_test_27',
      inviteCode: 'TRIP27',
      members: const {'user_test_27': MemberRole.owner},
      dayLocations: {
        Trip.dateToKey(day): ['Lisbon'],
      },
      createdAt: DateTime(2026, 10, 1),
      updatedAt: DateTime(2026, 10, 1),
    );

    Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = MockTripRepository();
      await repo.createTrip(trip);
      final container = ProviderContainer(overrides: [
        activeTripProvider.overrideWith((ref) => trip),
        effectiveActiveTripIdProvider.overrideWith((ref) => trip.id),
        tripRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: Scaffold(body: home))));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('Req 1: Day opens with a low header, which a double tap opens',
        (tester) async {
      await pump(tester, const DayPlannerView());
      expect(find.text('Wake up').hitTestable(), findsNothing);

      await toggleHeader(tester);
      expect(find.text('Wake up').hitTestable(), findsOneWidget);
      expect(find.text('Sleep at').hitTestable(), findsOneWidget);

      await toggleHeader(tester);
      expect(find.text('Wake up').hitTestable(), findsNothing);
    });

    testWidgets('Req 2: Settings can start the guided tour anytime',
        (tester) async {
      await pump(tester, const SettingsScreen());
      expect(keyed('settings_welcome_tour_card'), findsOneWidget);
      expect(find.text('Show me around'), findsOneWidget);
    });

    testWidgets('Req 2: the note about the tour can be dismissed for good',
        (tester) async {
      final container = await pump(tester, const DayPlannerView());
      container.read(welcomeTourCompletedProvider.notifier).setCompleted(false);
      await tester.pumpAndSettle();
      expect(keyed('welcome_tour_banner'), findsOneWidget);
      expect(find.text('New to Trippy?'), findsOneWidget);

      await tapKey(tester, 'welcome_tour_banner_dismiss_button');
      expect(keyed('welcome_tour_banner'), findsNothing);
      expect(container.read(welcomeTourCompletedProvider), isTrue);
    });

    testWidgets('Req 2: the tour lists tasks, runs one and can be stopped',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: GuidedTourApp())));
      // The sample documents are drawn first, which takes real time
      for (var i = 0; i < 100 && keyed('tour_list').evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Show me around'), findsOneWidget);
      expect(find.text('0 of 5 done'), findsOneWidget);

      await tester.tap(keyed('tour_task_booking'));
      for (var i = 0; i < 40 && keyed('tour_hint').evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Tap the wallet at the top'), findsOneWidget);
      expect(keyed('tour_done'), findsNothing);

      await tester.tap(keyed('tour_stop'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0 of 5 done'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
