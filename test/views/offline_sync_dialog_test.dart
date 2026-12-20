import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/offline_sync_dialog.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        return Directory.systemTemp.path;
      },
    );
  });

  group('OfflineSyncDialog Widget Tests', () {
    late Trip testTrip;

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      await AttachmentCacheService().cacheBytesDirectly(
        'https://example.com/japan_pass.pdf',
        Uint8List.fromList([1, 2, 3]),
      );

      testTrip = Trip(
        id: 'trip_japan_2026',
        title: 'Japan Cherry Blossom 2026',
        destination: 'Tokyo, Kyoto, Osaka',
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 4, 15),
        inviteCode: 'JAPN-26',
        ownerId: 'user_current',
        members: const {'user_current': MemberRole.owner},
        attachments: ['https://example.com/japan_pass.pdf'],
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
    });

    testWidgets('Renders offline dialog with trip details and sync button', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(MockTripRepository()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => OfflineSyncDialog.show(context, trip: testTrip),
                  child: const Text('Open Sync'),
                ),
              ),
            ),
          ),
        ),
      );

      // Tap button to open dialog
      await tester.tap(find.text('Open Sync'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify dialog elements
      expect(find.text('Offline Travel Mode'), findsOneWidget);
      expect(find.text('Japan Cherry Blossom 2026'), findsOneWidget);
      expect(find.text('Stays & Lodgings'), findsOneWidget);
      expect(find.text('Flights & Transportation'), findsOneWidget);
      expect(find.text('Daily Activities'), findsOneWidget);
      expect(find.text('Files & Attachments'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);

      // Tap sync button
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify completion
      expect(find.text('Ready for Offline Travel'), findsOneWidget);
    });

    testWidgets('Shows Group Shared Items breakdown for group-linked trip', (tester) async {
      final repo = MockTripRepository();
      final now = DateTime(2026, 4, 1);
      final baseTrip = Trip(
        id: 'trip_group_dialog',
        title: 'Group Kyoto Adventure',
        destination: 'Kyoto',
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 4, 5),
        inviteCode: 'KYOT-26',
        ownerId: 'user_current',
        members: const {'user_current': MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );
      await repo.createTrip(baseTrip);
      await repo.createTripGroup(
        group: TripGroup(
          id: 'grp_dialog_1',
          title: 'Kyoto Crew',
          destination: 'Kyoto',
          startDate: DateTime(2026, 4, 1),
          endDate: DateTime(2026, 4, 5),
          inviteCode: 'GRP-KYO1',
          createdByUserId: 'user_current',
          memberUserIds: const ['user_current'],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        initialPartyTrip: baseTrip,
        partyDisplayName: 'Alex',
        partyColorHex: '#3B82F6',
      );
      final groupAct = Activity(
        id: 'act_grp_dialog',
        tripId: 'trip_group_dialog',
        title: 'Group Ramen Tour',
        date: DateTime(2026, 4, 2),
        startTime: '18:00',
      );
      await repo.addActivity(groupAct);
      await repo.upgradeActivityToGroup(
        groupId: 'grp_dialog_1',
        activity: groupAct,
        ownerPartyName: 'Alex',
      );
      final linkedTrip = (await repo.getTripById('trip_group_dialog'))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      OfflineSyncDialog.show(context, trip: linkedTrip),
                  child: const Text('Open Group Sync'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Group Sync'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Group Shared Items'), findsOneWidget);
      expect(find.text('1 active group items included'), findsOneWidget);
    });
  });
}
