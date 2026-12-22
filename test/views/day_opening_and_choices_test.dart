import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/core/utils/attachment_upload_helper.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/display_providers.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/dashboard/trip_photo_editor.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/day_planner/day_timeline.dart';
import 'package:trippy/views/ui/ui.dart';

import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart';

class _Chosen extends ActiveTripIdNotifier {
  @override
  String? build() => 't';
}

void main() {
  group('A day opens where it matters', () {
    final today = DateTime(2027, 5, 3);
    late StreamController<List<Flight>> flights;

    Activity plan(String id, String start, String end) => Activity(
        id: id,
        tripId: 't',
        title: id,
        date: today,
        startTime: start,
        endTime: end,
        category: ActivityCategory.attraction);

    Future<void> open(WidgetTester tester, DateTime now, List<Activity> plans,
        {bool flightsLate = false}) async {
      tester.view.physicalSize = mobile;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      flights = StreamController();
      addTearDown(flights.close);
      if (!flightsLate) flights.add([]);
      final repo = UserScopedTripRepository();
      await repo.createTrip(buildTrip('t', maya));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          tripRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue(maya),
          currentTimeProvider.overrideWithValue(now),
          activeTripIdProvider.overrideWith(_Chosen.new),
          activeTripActivitiesProvider
              .overrideWith((ref) => Stream.value(plans)),
          activeTripFlightsProvider.overrideWith((ref) => flights.stream),
        ],
        child: MaterialApp(
            theme: AppTheme.light,
            home: DayPlannerView(
                onActivityTap: (_) {}, onStayTap: (_) {}, onFlightTap: (_) {})),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    double offset(WidgetTester tester) => tester
        .widget<SingleChildScrollView>(
            keyed('day_planner_timeline_scroll_view'))
        .controller!
        .offset;

    testWidgets('today at what goes on, or what comes next', (tester) async {
      final plans = [
        plan('Castle', '08:00', '09:00'),
        plan('Museum', '14:00', '16:00')
      ];
      await open(tester, DateTime(2027, 5, 3, 8, 30), plans);
      expect(offset(tester), DayTimeline.offsetOf(8 * 60 + 30));
      expect(keyed('timeline_now'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, DateTime(2027, 5, 3, 8, 10), plans);
      expect(find.text('8 AM'), findsNothing,
          reason: 'the marker would cover the label');
      expect(find.text('9 AM'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, DateTime(2027, 5, 3, 11), plans);
      expect(offset(tester), DayTimeline.offsetOf(14 * 60));
    });

    testWidgets('an empty day at 8, without the line of now', (tester) async {
      await open(tester, DateTime(2027, 1, 1, 15), []);
      expect(offset(tester), DayTimeline.offsetOf(8 * 60));
      expect(keyed('timeline_now'), findsNothing);
    });

    testWidgets('waits for late flights, then stays where the user scrolls',
        (tester) async {
      await open(tester, DateTime(2027, 5, 3, 7),
          [plan('Museum', '14:00', '16:00')],
          flightsLate: true);
      final flight = Flight(
          id: 'f',
          tripId: 't',
          airline: 'TAP',
          flightNumber: 'TP 202',
          departureAirport: 'Lisbon (LIS)',
          arrivalAirport: 'Funchal (FNC)',
          departureTime: DateTime(2027, 5, 3, 10),
          arrivalTime: DateTime(2027, 5, 3, 12));
      flights.add([flight]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final opened = offset(tester);
      expect(opened, lessThan(DayTimeline.offsetOf(14 * 60)));

      await tester.drag(
          keyed('day_planner_timeline_scroll_view'), const Offset(0, -90));
      await tester.pump(const Duration(seconds: 1));
      final scrolled = offset(tester);
      expect(scrolled, greaterThan(opened));
      flights.add([flight, flight.copyWith(id: 'g')]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(offset(tester), scrolled);
    });
  });

  group('Light or dark', () {
    test('is kept for the next start, also when files are cleared', () async {
      final first = ProviderContainer();
      await first.read(themeModeProvider.notifier).choose(ThemeMode.dark);
      first.dispose();

      final storage = AttachmentStorage.create();
      await storage.saveFile('document', Uint8List(4));
      await storage.clearAll();
      expect(await storage.hasFile('document'), isFalse);

      final next = ProviderContainer();
      addTearDown(next.dispose);
      next.listen(themeModeProvider, (_, _) {});
      await pumpEventQueue();
      expect(next.read(themeModeProvider), ThemeMode.dark);
      await next.read(themeModeProvider.notifier).choose(ThemeMode.system);
      expect(await storage.hasFile('trippy_theme_mode'), isFalse);
    });

    test('something unknown is ignored', () async {
      await AttachmentStorage.create().saveFile(
          'trippy_theme_mode', Uint8List.fromList(utf8.encode('purple')));
      final app = ProviderContainer();
      addTearDown(app.dispose);
      app.listen(themeModeProvider, (_, _) {});
      await pumpEventQueue();
      expect(app.read(themeModeProvider), ThemeMode.system);
    });
  });

  group('A photo for a trip', () {
    late List<Uint8List> stored;
    late bool fails;

    setUp(() {
      stored = [];
      fails = false;
      AttachmentUploadHelper.storeOverride = (bytes) async {
        if (fails) throw AttachmentUploadException('The upload failed.');
        stored.add(bytes);
        return 'https://example.com/photo.png';
      };
    });
    tearDown(() {
      AttachmentUploadHelper.storeOverride = null;
      TripPhotoEditor.photoOverride = null;
    });

    Future<Object?> open(WidgetTester tester, Uint8List photo) async {
      TripPhotoEditor.photoOverride = photo;
      Object? result = 'nothing yet';
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () async =>
                      result = await pickTripPhoto(context, 't'),
                  child: const Text('Pick')))));
      await tester.tap(find.text('Pick'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(seconds: 1));
      return result;
    }

    Future<void> use(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(keyed('use_trip_photo'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('is cut to the header and drawn anew, without its metadata',
        (tester) async {
      // A PNG with a text entry, as a camera would write the location
      final file = File('web/icons/Icon-192.png').readAsBytesSync();
      const secret = 'GPS 38.7139 -9.1334';
      final text = [...latin1.encode('Comment\u0000$secret')];
      final chunk = BytesBuilder()
        ..add((ByteData(4)..setUint32(0, text.length)).buffer.asUint8List())
        ..add(latin1.encode('tEXt'))
        ..add(text)
        ..add((ByteData(4)
              ..setUint32(0, _crc([...latin1.encode('tEXt'), ...text])))
            .buffer
            .asUint8List());
      final photo = Uint8List.fromList(
          [...file.take(33), ...chunk.toBytes(), ...file.skip(33)]);
      expect(latin1.decode(photo), contains(secret));

      await open(tester, photo);
      expect(keyed('trip_photo_frame'), findsOneWidget);
      fails = true;
      await use(tester);
      expect(find.text('The upload failed.'), findsOneWidget);
      fails = false;
      await use(tester);
      expect(keyed('trip_photo_frame'), findsNothing);
      expect(latin1.decode(stored.single), isNot(contains('GPS')));
      final size = await tester.runAsync(() async {
        final image = await decodeImageFromList(stored.single);
        return Size(image.width.toDouble(), image.height.toDouble());
      });
      expect(size, const Size(1200, 500));
    });

    testWidgets('that cannot be read cannot be used', (tester) async {
      await open(tester, Uint8List.fromList([1, 2, 3]));
      expect(find.textContaining('can\'t be read'), findsOneWidget);
      expect(tester.widget<BusyButton>(keyed('use_trip_photo')).onPressed,
          isNull);
    });

    testWidgets('that does not load leaves the drawing', (tester) async {
      final trip = buildTrip('t', maya)
          .copyWith(coverImageUrl: 'https://example.com/gone.png');
      await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
              theme: AppTheme.light, home: TripPicture.of(trip))));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(TripPicture), matching: find.byType(CustomPaint)),
          findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}

int _crc(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}
