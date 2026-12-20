import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/welcome_tour_dialog.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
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
  final String uid = 'user_test_27';
  @override
  final String email = 'user27@example.com';
  @override
  final String? displayName = 'Test User 27';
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
  group('Iteration #27 Requirements Tests', () {
    late MockTripRepository mockRepo;
    late Trip testTrip;
    final testDate = DateTime(2026, 11, 1);

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      mockRepo = MockTripRepository();
      testTrip = Trip(
        id: 'trip_iter27',
        title: 'Thailand Explorer',
        destination: 'Bangkok, Thailand',
        startDate: testDate,
        endDate: DateTime(2026, 11, 5),
        ownerId: 'user_test_27',
        inviteCode: 'TRIP27',
        members: {'user_test_27': MemberRole.owner},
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

    testWidgets(
        'Req 1: Day Planner header is compact by default with subtle down arrow',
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
            tripRepositoryProvider.overrideWithValue(mockRepo),
            welcomeTourCompletedProvider.overrideWith(() => WelcomeTourCompletedNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DayPlannerView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Initially in compact mode: Wake up at and Sleep at are hidden
      expect(find.text('WAKE UP AT'), findsNothing);
      expect(find.text('SLEEP AT'), findsNothing);

      // 2. Subtle down arrow under the date is present
      final expandArrow =
          find.byKey(const ValueKey('day_planner_header_expand_arrow'));
      expect(expandArrow, findsOneWidget);

      // 3. Double tap toggles to expanded mode
      final headerGesture =
          find.byKey(const ValueKey('day_planner_header_double_tap_gesture'));
      await tester.tap(headerGesture);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(headerGesture);
      await tester.pumpAndSettle();

      // 4. In expanded mode, Wake up and Sleep at are revealed
      expect(find.text('WAKE UP AT'), findsWidgets);
      expect(find.text('SLEEP AT'), findsWidgets);

      // 5. Double tap in expanded mode toggles back to compact mode
      await tester.tap(headerGesture);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(headerGesture);
      await tester.pumpAndSettle();

      // 6. Compact mode is restored
      expect(find.text('WAKE UP AT'), findsNothing);
      expect(find.text('SLEEP AT'), findsNothing);
      expect(find.byKey(const ValueKey('day_planner_header_expand_arrow')),
          findsOneWidget);
    });

    testWidgets(
        'Req 2: Welcome Tour Dialog steps through core features and can be skipped',
        (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      late WidgetRef capturedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(
                () => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (ctx, ref, _) {
                capturedRef = ref;
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => WelcomeTourDialog.show(ctx, ref),
                      child: const Text('Open Tour'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the tour dialog
      await tester.tap(find.text('Open Tour'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('welcome_tour_dialog')), findsOneWidget);
      expect(find.text('Welcome to Trippy'), findsOneWidget);
      expect(find.text('Step 1 of 6'), findsOneWidget);
      expect(find.text('Visual 24-Hour Day Planner'), findsOneWidget);

      // Step to Slide 2
      final nextBtn = find.byKey(const ValueKey('welcome_tour_next_button'));
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 6'), findsOneWidget);
      expect(find.text('Multi-Day Overview & Route Maps'), findsOneWidget);

      // Back button works
      final backBtn = find.byKey(const ValueKey('welcome_tour_back_button'));
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 6'), findsOneWidget);

      // Skip button closes the tour dialog and updates state
      final skipBtn = find.byKey(const ValueKey('welcome_tour_skip_button'));
      expect(skipBtn, findsOneWidget);
      await tester.tap(skipBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('welcome_tour_dialog')), findsNothing);
      expect(capturedRef.read(welcomeTourCompletedProvider), isTrue);
    });

    testWidgets(
        'Req 2: Settings screen contains Welcome Guide card and launches tour anytime',
        (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(mockRepo),
            authServiceProvider.overrideWithValue(
                _FakeAuthService(_FakeUser())),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify the Welcome Tour Card is present in Settings
      final tourCard =
          find.byKey(const ValueKey('settings_welcome_tour_card'));
      expect(tourCard, findsOneWidget);
      expect(find.text('Welcome Guide & Feature Tour'), findsOneWidget);

      // Tapping Start Tour opens the Welcome Tour dialog
      final startBtn =
          find.byKey(const ValueKey('start_welcome_tour_button'));
      expect(startBtn, findsOneWidget);
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('welcome_tour_dialog')), findsOneWidget);
      expect(find.text('Close'), findsOneWidget); // Is a revisit, displays "Close"

      // Close the tour
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome_tour_dialog')), findsNothing);
    });

    testWidgets(
        'Req 2: Non-intrusive Welcome Tour Banner displays when tour not completed and can be dismissed',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      late WidgetRef capturedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTripIdProvider.overrideWith(
                () => _FakeActiveTripIdNotifier(testTrip.id)),
            activeTripProvider.overrideWith((ref) => testTrip),
            tripRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (ctx, ref, _) {
                capturedRef = ref;
                return const Scaffold(
                  body: DayPlannerView(),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure provider is set to false (uncompleted)
      capturedRef.read(welcomeTourCompletedProvider.notifier).setCompleted(false);
      await tester.pumpAndSettle();

      // Banner should be visible
      expect(find.byKey(const ValueKey('welcome_tour_banner')), findsOneWidget);
      expect(find.text('New to Trippy?'), findsOneWidget);

      // Clicking Start Tour from banner opens the dialog
      await tester.tap(find.byKey(const ValueKey('welcome_tour_banner_start_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome_tour_dialog')), findsOneWidget);

      // Close dialog
      await tester.tap(find.byKey(const ValueKey('welcome_tour_skip_button')));
      await tester.pumpAndSettle();

      // Now that it was skipped, banner is gone
      expect(find.byKey(const ValueKey('welcome_tour_banner')), findsNothing);
    });
  });
}
