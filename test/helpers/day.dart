import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/date_formatters.dart';

import 'group_trip_fixtures.dart' show tapKey;

Finder keyed(String key) => find.byKey(ValueKey(key));

/// The day that is open in Day, by the button that lists the days
void expectOpenDay(DateTime day) => expect(
    find.descendant(
        of: keyed('day_list_button'),
        matching: find.text(DateFormatters.dayHeader.format(day))),
    findsOneWidget);

/// Taps a day in the header.
Future<void> tapStrip(WidgetTester tester, DateTime day) =>
    tapKey(tester, 'day_strip_${day.year}-${day.month}-${day.day}');

/// Picks a day from the list of all days.
Future<void> pickFromList(WidgetTester tester, int number,
    {String button = 'day_list_button'}) async {
  await tapKey(tester, button);
  await tester.scrollUntilVisible(keyed('go_to_day_$number'), 200,
      scrollable: find.byType(Scrollable).last);
  await tapKey(tester, 'go_to_day_$number');
}

/// Opens or folds the header of a phone.
Future<void> toggleHeader(WidgetTester tester) async {
  final space =
      tester.getTopLeft(keyed('trip_header_space')) + const Offset(3, 12);
  await tester.tapAt(space);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(space);
  await tester.pumpAndSettle();
}

bool routeStopChosen(WidgetTester tester, String stop) =>
    tester
        .widget<IconButton>(keyed('route_stop_checkbox_$stop'))
        .isSelected ??
    false;
