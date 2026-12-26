import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/common/documents_badge.dart';
import 'package:trippy/views/day_planner/day_header.dart';
import 'package:trippy/views/day_planner/day_places.dart';
import 'package:trippy/views/logistics/widgets/activity_card_widget.dart';
import 'package:trippy/views/logistics/widgets/calendar_itinerary_view.dart';
import 'package:trippy/views/logistics/widgets/flight_day_card_widget.dart';
import 'package:trippy/views/plans/plan_parts.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  Activity activity({List<String> files = const [], List<String> links = const []}) =>
      Activity(
        id: 'a',
        tripId: 't',
        date: DateTime(2026, 12, 21),
        startTime: '10:00',
        title: 'Castle',
        attachments: files,
        links: links,
      );

  Future<void> show(WidgetTester tester, Widget child) =>
      tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SizedBox(width: 220, child: child)),
        ),
      ));

  final clip = find.byIcon(Icons.attach_file_rounded);

  testWidgets('the board marks activities with files or links', (tester) async {
    await show(tester, ActivityCardWidget(activity: activity()));
    expect(clip, findsNothing);

    await show(
        tester, ActivityCardWidget(activity: activity(files: ['A|https://a.b/c.pdf'])));
    expect(clip, findsOneWidget);

    await show(tester, ActivityCardWidget(activity: activity(links: ['https://a.b'])));
    expect(clip, findsOneWidget);
    expect(find.textContaining('10:00'), findsOneWidget);
  });

  testWidgets('so do the plans of a flight or stay', (tester) async {
    await show(tester, LinkedPlan(activity()));
    expect(clip, findsNothing);
    await show(tester,
        LinkedPlan(activity(files: ['A|https://a.b/c.pdf'], links: ['https://a.b'])));
    expect(clip, findsOneWidget);
    expect(find.byTooltip(DocumentsBadge.text(2)), findsOneWidget);
  });

  testWidgets('flights and stays have it too', (tester) async {
    final flight = Flight(
      id: 'f',
      tripId: 't',
      airline: 'TAP',
      flightNumber: '202',
      departureAirport: 'EWR',
      arrivalAirport: 'LIS',
      departureTime: DateTime(2026, 12, 20, 10),
      arrivalTime: DateTime(2026, 12, 20, 18),
    );
    await show(tester, FlightDayCardWidget(flight: flight));
    expect(clip, findsNothing);
    await show(tester,
        FlightDayCardWidget(flight: flight.copyWith(links: ['https://a.b'])));
    expect(clip, findsOneWidget);

    final stay = Stay(
      id: 's',
      tripId: 't',
      type: StayType.hotel,
      name: 'Riverside Hotel with a long name',
      address: 'Porto',
      checkInDate: DateTime(2026, 12, 20),
      checkOutDate: DateTime(2026, 12, 22),
      attachments: const ['A|https://a.b/c.pdf'],
    );
    final place = DayPlace(stay.name, stay: stay);
    await show(
        tester,
        DayAnchors(
            wakeUp: 'Home',
            sleep: place.title,
            sleepDocuments: place.documentCount));
    expect(clip, findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: CalendarItineraryView(
          trip: buildTrip('t', 'me'),
          day: DateTime(2026, 12, 20),
          stays: [stay],
          flights: [flight],
          activitiesByDay: const {},
        ),
      ),
    ));
    expect(find.byTooltip(DocumentsBadge.text(1)), findsOneWidget);
  });
}
