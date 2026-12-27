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
import 'package:trippy/services/documents/document_vault.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/offline_sync_dialog.dart';

import '../helpers/memory_firestore.dart';
import '../helpers/travel_documents.dart';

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

    /// Reading the trip does not finish on the test clock
    Future<void> finish(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    setUp(() async {
      AttachmentStorage.testOverride = AttachmentStorageMemory();
      await AttachmentCacheService().cacheBytesDirectly(
        'https://example.com/japan_pass.pdf',
        Uint8List.fromList([1, 2, 3]),
      );

      testTrip = Trip(
        id: 'trip_offline',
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

    testWidgets('Travel documents are kept encrypted, only on phones', (tester) async {
      final repo = MockTripRepository();
      await repo.createTrip(testTrip);
      final db = MemoryFirestore()
        ..put('trips/trip_offline', testTrip.toMap());
      final server = TestDocumentServer(db, 'user_current');
      await tester.runAsync(() => server.addToTrip(
          'trip_offline',
          TravelDocumentKind.passport,
          {'nationality': 'US', 'number': 'X1', 'validUntil': '2033-01-01'},
          travelerId: 'user_current',
          id: '0123456789abcdef'));
      final vault = MemoryVault();
      for (final keeps in [true, false]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('user_current'),
            travelDocumentServerProvider.overrideWithValue(server),
            travelDocumentDataProvider
                .overrideWithValue(TestDocumentData(server)),
            documentVaultProvider
                .overrideWithValue(keeps ? vault : const NoVault()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      OfflineSyncDialog.show(context, trip: testTrip),
                  child: const Text('Open Sync'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('Open Sync'));
        await tester.pump();
        await finish(tester);
        expect(find.text('US passport'), keeps ? findsOneWidget : findsNothing);
      }
      expect(vault.kept.keys, ['trip_offline/0123456789abcdef']);
    });

    testWidgets('Saves the plans and files, and removes the files again', (tester) async {
      final repo = MockTripRepository();
      await repo.createTrip(testTrip);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRepositoryProvider.overrideWithValue(repo),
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

      // It starts by itself, and the only file is there already
      await finish(tester);
      expect(find.text('Save for offline'), findsOneWidget);
      expect(find.text('Everything is saved'), findsOneWidget);
      expect(find.text('Plans, notes and files open without a connection.'),
          findsOneWidget);
      expect(find.text('japan_pass.pdf'), findsOneWidget);

      // The files can be removed again
      await tester.tap(find.byKey(const ValueKey('offline_remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove files').last);
      await finish(tester);
      expect(
          await AttachmentCacheService()
              .isCached('https://example.com/japan_pass.pdf'),
          isFalse);
    });

    testWidgets('Files of the group are saved too', (tester) async {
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
        attachments: const ['Group voucher|https://example.com/group.pdf'],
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

      await finish(tester);
      expect(find.text('Group voucher'), findsOneWidget);
    });
  });
}
