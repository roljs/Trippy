import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/flight.dart';
import 'package:trippy/models/stay.dart';
import 'package:trippy/views/logistics/widgets/trip_board.dart';

import '../helpers/day.dart';

void main() {
  final days = [for (var day = 10; day < 14; day++) DateTime(2026, 10, day)];
  Stay stay(String id, String city, int from, int to) => Stay(
        id: id,
        tripId: 'trip',
        type: StayType.hotel,
        name: 'Hotel $city',
        address: '$city, Portugal',
        checkInDate: DateTime(2026, 10, from),
        checkOutDate: DateTime(2026, 10, to),
      );

  /// Each of the four days is 320 wide.
  Future<void> pump(
    WidgetTester tester, {
    List<Stay> stays = const [],
    List<Flight> flights = const [],
    String? start,
    ValueChanged<Stay>? onStayTap,
    ValueChanged<Flight>? onFlightTap,
    VoidCallback? onEditEnds,
    void Function(DateTime, DateTime)? onAddStay,
  }) async {
    tester.view.physicalSize = const Size(1280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TripBoard(
          days: days,
          stays: stays,
          flights: flights,
          start: start,
          day: days.first,
          onDayShown: (_) {},
          column: (day, index) => const SizedBox(),
          onStayTap: onStayTap ?? (_) {},
          onFlightTap: onFlightTap ?? (_) {},
          onEditEnds: onEditEnds,
          onAddStay: onAddStay,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a night is written between its two days', (tester) async {
    await pump(tester, stays: [stay('a', 'Lisbon', 10, 12)]);
    // The first night is from the middle of day 1 to the middle of day 2
    for (final (text, center) in [
      ('Night 1, Lisbon', 320.0),
      ('Night 2, Lisbon', 640.0),
      ('Night 3', 960.0),
    ]) {
      expect(tester.getCenter(find.text(text)).dx, closeTo(center, 5));
    }
    expect(tester.getCenter(find.text('Night 1, Lisbon')).dy,
        lessThan(tester.getTopLeft(keyed('board_stay_a')).dy));
  });

  testWidgets('a stay reaches from the day of check-in to that of check-out',
      (tester) async {
    Stay? opened;
    await pump(tester,
        stays: [stay('a', 'Lisbon', 10, 12), stay('b', 'Porto', 12, 13)],
        onStayTap: (s) => opened = s);
    final lisbon = tester.getRect(keyed('board_stay_a'));
    final porto = tester.getRect(keyed('board_stay_b'));
    expect(lisbon.left, closeTo(160, 5));
    expect(lisbon.right, closeTo(800, 5));
    expect(porto.right, closeTo(1120, 5));
    expect(porto.top, lisbon.top);
    expect(find.text('Lisbon · 2 nights'), findsOneWidget);
    expect(find.text('Porto · 1 night'), findsOneWidget);

    await tester.tap(find.text('Hotel Porto'));
    expect(opened?.id, 'b');
  });

  testWidgets('stays of the same night go below each other', (tester) async {
    await pump(tester,
        stays: [stay('a', 'Lisbon', 10, 13), stay('b', 'Porto', 11, 12)]);
    expect(tester.getRect(keyed('board_stay_b')).top,
        greaterThanOrEqualTo(tester.getRect(keyed('board_stay_a')).bottom));
  });

  testWidgets('a night without a stay can be filled', (tester) async {
    (DateTime, DateTime)? added;
    await pump(tester,
        stays: [stay('a', 'Lisbon', 10, 12)],
        onAddStay: (from, to) => added = (from, to));
    expect(find.text('Add a stay'), findsOneWidget);
    await tester.tap(keyed('board_no_stay_3'));
    expect(added, (days[2], days[3]));
  });

  testWidgets('who cannot change the trip only sees that a stay is missing',
      (tester) async {
    await pump(tester);
    expect(find.text('No stay yet'), findsNWidgets(3));
    expect(find.text('Add a stay'), findsNothing);
    expect(find.text('Set start'), findsNothing);
  });

  testWidgets('a night flight is a bar, a flight of one day is not',
      (tester) async {
    Flight flight(String id, DateTime from, DateTime to) => Flight(
          id: id,
          tripId: 'trip',
          airline: 'TAP',
          flightNumber: 'TP202',
          departureAirport: 'Newark (EWR)',
          arrivalAirport: 'Lisbon (LIS)',
          departureTime: from,
          arrivalTime: to,
        );
    Flight? opened;
    await pump(tester,
        flights: [
          flight('night', DateTime(2026, 10, 10, 19), DateTime(2026, 10, 11, 7)),
          flight('day', DateTime(2026, 10, 12, 9), DateTime(2026, 10, 12, 11)),
        ],
        onFlightTap: (f) => opened = f);
    final bar = tester.getRect(keyed('board_flight_night'));
    expect(bar.left, closeTo(160, 5));
    expect(bar.right, closeTo(480, 5));
    expect(find.text('Night 1, in the air'), findsOneWidget);
    expect(keyed('board_flight_day'), findsNothing);
    expect(keyed('board_no_stay_1'), findsNothing);
    await tester.tap(keyed('board_flight_night'));
    expect(opened?.id, 'night');
  });

  testWidgets('the first and last half day say where the trip starts and ends',
      (tester) async {
    var edited = 0;
    await pump(tester, start: 'Home', onEditEnds: () => edited++);
    expect(
        find.descendant(
            of: keyed('board_start'), matching: find.text('Home')),
        findsOneWidget);
    expect(tester.getSize(keyed('board_start')).width, closeTo(160, 5));
    expect(find.text('Set finish'), findsOneWidget);
    await tester.tap(keyed('board_finish'));
    expect(edited, 1);
  });
}
