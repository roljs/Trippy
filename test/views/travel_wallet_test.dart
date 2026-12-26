import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/attachment_upload_helper.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/add_flight_sheet.dart';
import 'package:trippy/views/common/add_stay_sheet.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/dashboard/trip_editor.dart';
import 'package:trippy/views/wallet/travel_wallet_screen.dart';
import '../helpers/group_trip_fixtures.dart';

const visaUrl = 'https://example.com/visa.pdf';
const passUrl = 'https://example.com/pass.pdf';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  late MockTripRepository repo;

  // The trip runs from 2 to 8 May 2027.
  final flight = Flight(
    id: 'f1',
    tripId: 'mine',
    airline: 'TAP',
    flightNumber: '202',
    departureAirport: 'JFK',
    arrivalAirport: 'LIS',
    departureTime: DateTime(2027, 5, 2, 9),
    arrivalTime: DateTime(2027, 5, 2, 21),
    attachments: const ['Boarding pass|$passUrl'],
  );
  final stay = Stay(
    id: 's1',
    tripId: 'mine',
    type: StayType.hotel,
    name: 'Alfama House',
    checkInDate: DateTime(2027, 5, 2),
    checkOutDate: DateTime(2027, 5, 5),
    attachments: const ['Voucher|https://example.com/v.pdf'],
  );
  final activity = Activity(
    id: 'a1',
    tripId: 'mine',
    date: DateTime(2027, 5, 6),
    startTime: '10:00',
    title: 'Museum',
    attachments: const ['Museum tickets|https://example.com/t.pdf'],
  );

  setUp(() async {
    AttachmentStorage.testOverride = AttachmentStorageMemory();
    await AttachmentCacheService().clearAll();
    repo = UserScopedTripRepository();
    await repo.createTrip(buildTrip('mine', me, title: 'Lisbon with friends')
        .copyWith(attachments: const ['Visa|$visaUrl']));
    await repo.addFlight(flight);
    await repo.addStay(stay);
    await repo.addActivity(activity);
  });

  /// Like pumpAndSettle, but also lets the PDF library work, which it does
  /// outside of the test's clock
  Future<void> settle(WidgetTester tester) async {
    final loading = find.byType(CircularProgressIndicator);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (i >= 5 && loading.evaluate().isEmpty) break;
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home,
    Size size, {
    DateTime? now,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      currentTimeProvider.overrideWithValue(now ?? DateTime(2027, 5, 2, 8)),
    ]);
    addTearDown(container.dispose);
    container.read(activeTripIdProvider.notifier).selectTrip('mine');
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ));
    await settle(tester);
  }

  Finder inSpotlight(String text) => find.descendant(
        of: find.byKey(const ValueKey('wallet_spotlight')),
        matching: find.text(text),
      );

  Future<void> pin(WidgetTester tester, String document) async {
    final menu = find.byTooltip('More for $document').last;
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin to the top'));
    await tester.pumpAndSettle();
  }

  Future<void> writeNotes(WidgetTester tester, String text) async {
    await tapKey(tester, 'sheet_tab_notes');
    final empty = find.byKey(const ValueKey('write_notes')).evaluate();
    await tapKey(tester, empty.isEmpty ? 'edit_notes' : 'write_notes');
    await tester.enterText(find.byKey(const ValueKey('notes_field')), text);
    await tester.pump();
    await tapKey(tester, 'save_notes');
  }

  for (final (name, size) in [('mobile', mobile), ('desktop', desktop)]) {
    group(name, () {
      testWidgets('wallet: spotlight, filters, type and pin', (tester) async {
        await AttachmentCacheService()
            .cacheBytesDirectly(passUrl, Uint8List.fromList([1]));
        await pump(tester, const TravelWalletScreen(), size);

        expect(inSpotlight('Boarding pass'), findsOneWidget);
        expect(inSpotlight('Voucher'), findsOneWidget);
        expect(inSpotlight('Museum tickets'), findsNothing);
        expect(find.byTooltip('Saved on this device'), findsOneWidget);

        // Trip documents, filtered: mark the visa as one and pin it.
        await tapKey(tester, 'wallet_filter_tripDocs');
        expect(find.byTooltip('More for Boarding pass'), findsNothing);
        await tester.tap(find.byTooltip('More for Visa'));
        await settle(tester);
        await tester.tap(find.text('Change type'));
        await settle(tester);
        await tapKey(tester, 'attachment_category_visa');
        expect(find.text('No documents here.'), findsOneWidget);

        await tapKey(tester, 'wallet_filter_ids');
        await pin(tester, 'Visa');
        await tapKey(tester, 'wallet_filter_all');
        expect(inSpotlight('Visa'), findsWidgets);

        final meta = (await repo.getTripById('mine'))!.attachmentMeta;
        expect(
          meta.of(visaUrl),
          const AttachmentMeta(
            category: AttachmentCategory.visa,
            isPinned: true,
            mimeType: 'application/pdf',
          ),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('wallet: swipes through documents full screen',
          (tester) async {
        for (final url in [passUrl, 'https://example.com/v.pdf']) {
          await AttachmentCacheService()
              .cacheBytesDirectly(url, Uint8List.fromList([1]));
        }
        await pump(tester, const TravelWalletScreen(), size);
        // On a wide window they are open beside the list
        if (size == mobile) {
          await tester.tap(inSpotlight('Boarding pass'));
          await settle(tester);
        }
        final count = size == mobile ? 2 : 4;
        Finder position(int n) => find.bySemanticsLabel('$n of $count');
        expect(position(1), findsOneWidget);
        expect(find.text('Saved on this device'), findsOneWidget);

        await tester.fling(
          find.byKey(const ValueKey('attachment_carousel')),
          const Offset(-300, 0),
          1000,
        );
        await settle(tester);
        expect(position(2), findsOneWidget);
        await tester.tap(find.byTooltip('Previous document'));
        await settle(tester);
        expect(position(1), findsOneWidget);
        if (size == mobile) {
          await tester.tap(find.byTooltip('Close'));
          await settle(tester);
        }
        expect(
            find.byKey(const ValueKey('travel_wallet_screen')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      for (final (sheet, widget, title) in <(String, Widget, String)>[
        ('flight', AddFlightSheet(flightToEdit: flight), 'Boarding pass'),
        ('stay', AddStaySheet(stayToEdit: stay), 'Voucher'),
        (
          'activity',
          AddActivitySheet(activityToEdit: activity),
          'Museum tickets'
        ),
      ]) {
        testWidgets('$sheet sheet: Docs & Links tab', (tester) async {
          await pump(tester, Scaffold(body: widget), size);
          expect(find.text('Docs & Links (1)'), findsOneWidget);
          expect(find.text(title), findsNothing);

          // Text typed on Details survives a visit to the other tabs.
          final code = find.byKey(ValueKey(
              sheet == 'flight' ? 'flight_number_field' : '${sheet}_code_field'));
          if (sheet == 'activity') {
            await tapKey(tester, 'section_header_booking_status');
          }
          await tester.ensureVisible(code);
          await tester.enterText(code, 'ABC123');
          await writeNotes(tester, 'Remember this');
          await tapKey(tester, 'sheet_tab_docs');
          expect(find.text(title), findsOneWidget);
          expect(find.byKey(const ValueKey('attachment_upload_button')),
              findsOneWidget);
          expect(code, findsNothing);

          await pin(tester, title);
          await tapKey(tester, 'save_item');

          final (meta, savedNotes) = switch (sheet) {
            'flight' => await repo
                .watchFlights('mine')
                .first
                .then((l) => (l.single.attachmentMeta, l.single.notes)),
            'stay' => await repo
                .watchStays('mine')
                .first
                .then((l) => (l.single.attachmentMeta, l.single.notes)),
            _ => await repo.watchActivities('mine').first.then((l) {
                final saved = l.firstWhere((a) => a.id == 'a1');
                return (saved.attachmentMeta, saved.notes);
              }),
          };
          expect(meta.values.single.isPinned, isTrue);
          expect(savedNotes, 'Remember this');
          expect(tester.takeException(), isNull);
        });
      }

      for (final (sheet, widget) in <(String, Widget)>[
        ('flight', AddFlightSheet(flightToEdit: flight)),
        ('stay', AddStaySheet(stayToEdit: stay)),
        ('activity', AddActivitySheet(activityToEdit: activity)),
        ('trip', const _OpenTripDialog()),
      ]) {
        testWidgets('$sheet: an upload is saved without pressing save',
            (tester) async {
          const url = 'https://example.com/new.pdf';
          AttachmentUploadHelper.uploadOverride = () async => url;
          addTearDown(() => AttachmentUploadHelper.uploadOverride = null);
          Future<(List<String>, Map<String, AttachmentMeta>)> stored() async =>
              switch (sheet) {
                'flight' => await repo.watchFlights('mine').first.then(
                    (l) => (l.single.attachments, l.single.attachmentMeta)),
                'stay' => await repo.watchStays('mine').first.then(
                    (l) => (l.single.attachments, l.single.attachmentMeta)),
                'activity' =>
                  await repo.watchActivities('mine').first.then((l) {
                    final a = l.firstWhere((a) => a.id == 'a1');
                    return (a.attachments, a.attachmentMeta);
                  }),
                _ => await repo
                    .getTripById('mine')
                    .then((t) => (t!.attachments, t.attachmentMeta)),
              };

          await pump(tester, Scaffold(body: widget), size);
          if (sheet == 'trip') await tapKey(tester, 'open_trip_dialog');
          await tapKey(tester, 'sheet_tab_docs');
          await tapKey(tester, 'attachment_upload_button');
          // Saved even before it has a name.
          expect((await stored()).$1, hasLength(2));
          await tester.enterText(
              find.widgetWithText(TextField, 'Name'), 'New pass');
          await tester.tap(find.text('Save name'));
          await tester.pumpAndSettle();
          expect(find.text('File attached and saved'), findsOneWidget);
          expect((await stored()).$1.last, 'New pass|$url');
          expect((await stored()).$1, hasLength(2));

          // So are its type and pin.
          await pin(tester, 'New pass');
          final (attachments, meta) = await stored();
          expect(meta.of(attachments.last).isPinned, isTrue);
          expect(meta.of(attachments.first).isPinned, isFalse);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('trip details: notes and documents have their own tab',
          (tester) async {
        await pump(
            tester, const Scaffold(body: _OpenTripDialog()), size);
        await tapKey(tester, 'open_trip_dialog');
        expect(find.text('Docs & Links (1)'), findsOneWidget);
        expect(find.text('Visa'), findsNothing);
        await writeNotes(tester, 'Pack light');
        await tapKey(tester, 'sheet_tab_docs');
        expect(find.text('Visa'), findsWidgets);
        expect(find.text('Pack light'), findsNothing);
        await tapKey(tester, 'save_trip');
        expect((await repo.getTripById('mine'))!.notes, 'Pack light');

        // Notes can be emptied again.
        await tapKey(tester, 'open_trip_dialog');
        await writeNotes(tester, '');
        expect((await repo.getTripById('mine'))!.notes, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('header: the wallet is next to the trip name at every stage',
          (tester) async {
        final button = find.byKey(const ValueKey('travel_wallet_button'));
        for (final now in [
          DateTime(2027, 4, 1),
          DateTime(2027, 5, 2),
          DateTime(2027, 6, 1),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, const AppNavScaffold(), size, now: now);
          final name = tester.getRect(find.descendant(
              of: find.byKey(const ValueKey('trip_switcher')).hitTestable(),
              matching: find.text('Lisbon with friends')));
          final wallet = tester.getRect(button);
          expect(wallet.left, greaterThanOrEqualTo(name.right - 1));
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('travel_wallet_screen')),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    });
  }
}

class _OpenTripDialog extends ConsumerWidget {
  const _OpenTripDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
        key: const ValueKey('open_trip_dialog'),
        onPressed: () =>
            openTripEditor(context, trip: ref.read(activeTripProvider)),
        child: Text(ref.watch(activeTripProvider)?.title ?? ''),
      );
}
