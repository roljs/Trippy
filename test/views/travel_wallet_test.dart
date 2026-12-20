import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:trippy/views/wallet/travel_wallet_screen.dart';
import '../helpers/group_trip_fixtures.dart';

const visaUrl = 'https://example.com/visa.pdf';
const passUrl = 'https://example.com/pass.pdf';

void main() {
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
    await tester.pumpAndSettle();
  }

  Finder inSpotlight(String text) => find.descendant(
        of: find.byKey(const ValueKey('wallet_spotlight')),
        matching: find.text(text),
      );

  for (final (name, size) in [('mobile', mobile), ('desktop', desktop)]) {
    group(name, () {
      testWidgets('wallet: spotlight, filters, type and pin', (tester) async {
        await AttachmentCacheService()
            .cacheBytesDirectly(passUrl, Uint8List.fromList([1]));
        await pump(tester, const TravelWalletScreen(), size);

        expect(inSpotlight('Boarding pass'), findsOneWidget);
        expect(inSpotlight('Voucher'), findsOneWidget);
        expect(inSpotlight('Museum tickets'), findsNothing);
        expect(find.byTooltip('Offline Ready'), findsOneWidget);

        // Trip documents, filtered: mark the visa as one and pin it.
        await tapKey(tester, 'wallet_filter_tripDocs');
        expect(find.text('Boarding pass'), findsNothing);
        await tester.tap(find.byTooltip('Document options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Change type'));
        await tester.pumpAndSettle();
        await tapKey(tester, 'attachment_category_visa');
        expect(find.text('No documents here.'), findsOneWidget);

        await tapKey(tester, 'wallet_filter_ids');
        await tester.tap(find.byTooltip('Pin to the top'));
        await tester.pumpAndSettle();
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
        await tester.tap(inSpotlight('Boarding pass'));
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);
        expect(find.text('Offline Ready'), findsOneWidget);

        await tester.fling(
          find.byKey(const ValueKey('attachment_carousel')),
          const Offset(-300, 0),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('2 of 2'), findsOneWidget);
        await tester.tap(find.byTooltip('Previous document'));
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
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

          // Text typed on Details survives a visit to the other tab.
          final notes = find.byWidgetPredicate((w) =>
              w is TextField &&
              (w.decoration?.labelText ?? '').startsWith('Notes'));
          await tester.ensureVisible(notes);
          await tester.enterText(notes, 'Remember this');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tapKey(tester, 'sheet_tab_docs');
          expect(find.text(title), findsOneWidget);
          expect(find.byKey(const ValueKey('attachment_upload_button')),
              findsOneWidget);
          expect(notes, findsNothing);

          await tester.tap(find.byTooltip('Pin to the top'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Save Changes'));
          await tester.tap(find.text('Save Changes'));
          await tester.pumpAndSettle();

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

      testWidgets('header: button while traveling, menu otherwise',
          (tester) async {
        final button = find.byKey(const ValueKey('travel_wallet_button'));
        final menuItem = find.byKey(const ValueKey('travel_wallet_menu_item'));

        await pump(tester, const AppNavScaffold(), size);
        expect(button, findsOneWidget);
        await tapKey(tester, 'trip_header_more_menu');
        expect(menuItem, findsNothing);
        await tester.tapAt(const Offset(5, 500));
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('travel_wallet_screen')), findsOneWidget);

        for (final now in [DateTime(2027, 4, 1), DateTime(2027, 6, 1)]) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, const AppNavScaffold(), size, now: now);
          expect(button, findsNothing);
          await tapKey(tester, 'trip_header_more_menu');
          expect(
            find.descendant(of: menuItem, matching: find.text('4')),
            findsOneWidget,
          );
          await tester.tap(menuItem);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('travel_wallet_screen')),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    });
  }
}
