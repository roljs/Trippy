import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_countries.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/logistics/logistics_view.dart';

import '../helpers/group_trip_fixtures.dart';

/// May 2 to 8, 2027: Thailand until the 5th, then a day nobody knows
void main() {
  late UserScopedTripRepository repo;
  setUp(() => repo = UserScopedTripRepository());

  Finder key(String value) => find.byKey(ValueKey(value));
  DateTime at(int day) => DateTime(2027, 5, day);

  Future<void> pump(WidgetTester tester,
      {MemberRole role = MemberRole.owner,
      Map<String, List<String>> countries = const {},
      Size size = const Size(360, 780)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await repo.createTrip(buildTrip('t', role == MemberRole.owner ? me : maya,
            others: {if (role != MemberRole.owner) me: role})
        .copyWith(destination: 'Mekong', dayCountries: countries, dayLocations: {
      '2027-05-05': ['Border crossing'],
      '2027-05-06': ['Vietnam', 'Hue'],
      '2027-05-07': ['Vietnam'],
    }));
    await repo.addStay(Stay(
      id: 's',
      tripId: 't',
      name: 'Riverside',
      address: 'Bangkok, Thailand',
      type: StayType.hotel,
      checkInDate: at(3),
      checkOutDate: at(5),
    ));
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      currentTimeProvider.overrideWithValue(DateTime(2027, 4)),
    ]);
    addTearDown(container.dispose);
    container.read(activeTripIdProvider.notifier).selectTrip('t');
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: LogisticsView())),
    ));
    await tester.pumpAndSettle();
  }

  Future<Trip> saved(WidgetTester tester) async =>
      (await tester.runAsync(() => repo.getTripById('t')))!;

  for (final size in [const Size(360, 780), desktop]) {
    testWidgets('Countries are checked once, at ${size.width.toInt()}dp',
        (tester) async {
      await pump(tester, size: size);
      expect(key('check_countries'), findsOneWidget);
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();

      // The day before the stay and the border crossing have none
      expect(find.text('Choose a country'), findsNWidgets(2));
      expect(find.textContaining('Border crossing'), findsWidgets);
      await tester.tap(key('country_run_2027-05-05'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'cambo');
      await tester.pumpAndSettle();
      await tester.tap(key('country_KH'));
      await tester.pumpAndSettle();
      expect(find.text('Cambodia'), findsOneWidget);

      await tester.tap(find.text('Looks right'));
      await tester.pumpAndSettle();
      expect(key('check_countries'), findsNothing);
      final trip = await saved(tester);
      expect(trip.dayCountries, {
        '2027-05-03': ['TH'],
        '2027-05-04': ['TH'],
        '2027-05-05': ['KH'],
        '2027-05-06': ['VN'],
        '2027-05-07': ['VN'],
        '2027-05-08': ['VN'],
      });
      // Names stay, unless they became a country
      expect(trip.dayLocations, {
        '2027-05-05': ['Border crossing'],
        '2027-05-06': ['Hue'],
      });
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('A day gets a main country, for the next days too, and places',
      (tester) async {
    await pump(tester, size: desktop);
    await tester.tap(key('board_places_2027-05-03'));
    await tester.pumpAndSettle();
    await tester.tap(key('day_main_country'));
    await tester.pumpAndSettle();
    expect(key('visited_VN'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'lao');
    await tester.pumpAndSettle();
    await tester.tap(key('country_LA'));
    await tester.pumpAndSettle();
    expect(find.text('Until Thailand ended'), findsOneWidget);

    await tester.enterText(key('day_place_field'), 'thai');
    await tester.pumpAndSettle();
    await tester.tap(key('add_country_TH'));
    await tester.pumpAndSettle();
    expect(key('day_country_TH'), findsOneWidget);
    // Typed and not added
    await tester.enterText(key('day_place_field'), 'Pakse');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final trip = await saved(tester);
    expect(trip.dayCountries, {
      '2027-05-03': ['LA', 'TH'],
      '2027-05-04': ['LA'],
    });
    expect(trip.dayLocations['2027-05-03'], ['Pakse']);
    expect(find.text('Laos, Thailand, Pakse'), findsOneWidget);
  });

  testWidgets('A Viewer sees the countries, and nothing is asked or changed',
      (tester) async {
    await pump(tester, role: MemberRole.viewer, size: desktop);
    expect(key('check_countries'), findsNothing);
    expect(find.text('Thailand, Bangkok'), findsWidgets);
    await tester.tap(key('board_places_2027-05-03'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect((await saved(tester)).dayCountries, isEmpty);
  });

  testWidgets('Trips with one country are not asked about', (tester) async {
    await repo.createTrip(buildTrip('t', me));
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
    ]);
    addTearDown(container.dispose);
    expect(container.read(countriesNeedCheckProvider), isFalse);
  });
}
