import 'package:flutter/material.dart';

import '../../../core/utils/trip_map_helper.dart';
import '../../../models/models.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';

/// Flights, time in the air, places and stays of the trip
Future<void> showTripInNumbers(
  BuildContext context, {
  required Trip trip,
  required List<Stay> stays,
  required List<Flight> flights,
  required Map<DateTime, List<Activity>> activitiesByDay,
}) {
  final route = TripMapHelper.extractRoute(
      trip: trip,
      stays: stays,
      flights: flights,
      activitiesByDay: activitiesByDay);
  final places = {
    for (final city in route.cities)
      if (!city.isOriginOrReturn) city.cityName.trim().toLowerCase(),
  }.length;
  final lodging = [
    for (final stay in stays)
      if (stay.overnightFlight == null) stay,
  ];
  final nights = lodging.fold(0, (sum, stay) => sum + stay.nights);
  final inTheAir = flights.fold(Duration.zero,
      (sum, flight) => sum + flight.duration);
  final plans =
      activitiesByDay.values.fold(0, (sum, list) => sum + list.length);
  final days = trip.daysCount;

  String many(int count, String one) => count == 1 ? one : '${one}s';
  final numbers = [
    ('${flights.length}', many(flights.length, 'flight')),
    if (inTheAir > Duration.zero) (durationText(inTheAir), 'in the air'),
    ('$places', '${many(places, 'place')} visited'),
    (
      '${lodging.length}',
      '${many(lodging.length, 'stay')}, ${nightsText(nights)}'
    ),
    ('$days', many(days, 'day')),
    ('$plans', plans == 1 ? 'activity' : 'activities'),
  ];

  return showDialog(
    context: context,
    builder: (context) {
      final c = context.tide;
      Widget tile((String, String) number) => Expanded(
            child: MergeSemantics(
              child: Container(
                padding: const EdgeInsets.all(TideSpace.s3),
                decoration: BoxDecoration(
                  color: c.primaryTint,
                  borderRadius: BorderRadius.circular(TideRadius.control),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(number.$1,
                        style:
                            TideText.title.copyWith(color: c.onPrimaryTint)),
                    Text(number.$2,
                        style:
                            TideText.label.copyWith(color: c.onPrimaryTint)),
                  ],
                ),
              ),
            ),
          );
      return AlertDialog(
        title: const Text('Trip in numbers'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(children: [
            for (var i = 0; i < numbers.length; i += 2) ...[
              if (i > 0) const SizedBox(height: TideSpace.s2),
              IntrinsicHeight(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tile(numbers[i]),
                      const SizedBox(width: TideSpace.s2),
                      if (i + 1 < numbers.length)
                        tile(numbers[i + 1])
                      else
                        const Spacer(),
                    ]),
              ),
            ],
          ]),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done')),
        ],
      );
    },
  );
}
