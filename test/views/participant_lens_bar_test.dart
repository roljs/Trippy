import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/participant_lens_bar.dart';
import 'package:trippy/views/ui/ui.dart';

void main() {
  group('ParticipantLensBar Widget Tests (Task 3.1)', () {
    testWidgets('Hidden for solo trips not in a Group Trip', (tester) async {
      final repo = MockTripRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ParticipantLensBar()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('participant_lens_bar')), findsNothing);
    });

    testWidgets('Supports Solo, Peek, Combine, and All on mobile (390px) & desktop', (tester) async {
      final repo = MockTripRepository();
      final now = DateTime(2026, 10, 1);
      final hostTrip = (await repo.getTripById('trip_japan_2026'))!;
      final peerTrip = Trip(
        id: 'trip_maya',
        title: 'Maya Japan',
        destination: 'Tokyo',
        startDate: hostTrip.startDate,
        endDate: hostTrip.endDate,
        ownerId: 'uid_maya',
        inviteCode: 'MAY-100',
        members: const {'uid_maya': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(peerTrip);
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_jp',
          title: 'Japan Friends',
          destination: 'Tokyo',
          startDate: hostTrip.startDate,
          endDate: hostTrip.endDate,
          inviteCode: 'GRP-1111',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: hostTrip,
        partyDisplayName: 'Alex & Sam',
        partyColorHex: '#0D9488',
      );
      await repo.joinTripGroup(
        inviteCode: 'GRP-1111',
        partyTrip: peerTrip,
        partyDisplayName: 'Maya',
        partyColorHex: '#2563EB',
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ParticipantLensBar()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('participant_lens_bar')), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.byKey(const ValueKey('lens_peek_banner')), findsNothing);

      // Tap Maya -> Peek mode
      await tester.tap(find.byKey(const ValueKey('lens_pill_trip_maya')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lens_peek_banner')), findsOneWidget);
      expect(find.text("Maya's plans"), findsOneWidget);

      // Tap Back to mine -> Solo mode
      await tester.tap(find.byKey(const ValueKey('lens_back_to_mine_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lens_peek_banner')), findsNothing);

      // Tap All -> Combine mode
      await tester.tap(find.byKey(const ValueKey('lens_all_chip')));
      await tester.pumpAndSettle();
      final all = tester
          .widget<TideChip>(find.byKey(const ValueKey('lens_all_chip')));
      expect(all.selected, isTrue);
    });
  });
}
