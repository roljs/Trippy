import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/city_color_helper.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../day_planner/day_places.dart';
import '../ui/ui.dart';

/// The day in the bar of Day and Itinerary. Opens the list of days.
class DayListButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const DayListButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(TideRadius.small),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: TideSpace.touch),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TideText.subhead.copyWith(color: context.tide.ink)),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded,
                    size: 18, color: context.tide.inkMuted),
              ]),
            ),
          ),
        ),
      );
}

/// Lets the user choose one of the days of the trip.
Future<DateTime?> pickTripDay(
        BuildContext context, List<DateTime> days, DateTime current) =>
    showEditor<DateTime>(
      context,
      (context) => Consumer(builder: (context, ref, _) {
        final activities = ref.watch(lensActivitiesByDayProvider);
        final flights = [
          for (final s in ref.watch(lensScopedFlightsProvider)) s.item,
        ];
        final trip = ref.watch(activeTripProvider);
        final stays = [
          for (final s in ref.watch(lensScopedStaysProvider)) s.item,
        ];
        return SheetFrame(
          title: 'Go to a day',
          children: [
            RowBlock(children: [
              for (final (index, day) in days.indexed)
                RowEntry(
                  key: ValueKey('go_to_day_${index + 1}'),
                  title:
                      'Day ${index + 1}, ${DateFormatters.dayHeader.format(day)}',
                  subtitle: [
                    ?trip?.getCustomLocationsForDate(day)?.firstOrNull ??
                        _cityOf(stays, day),
                    _planCount((activities[day]?.length ?? 0) +
                        flightsDuring(flights, day).length),
                  ].join(' · '),
                  selected: isSameDay(day, current),
                  onTap: () => Navigator.pop(context, day),
                ),
            ]),
          ],
        );
      }),
    );

String? _cityOf(List<Stay> stays, DateTime day) {
  final stay = stayOnNight(stays, day);
  return stay == null ? null : CityColorHelper.extractCityForStay(stay);
}

String _planCount(int count) => switch (count) {
      0 => 'Nothing planned',
      1 => '1 plan',
      _ => '$count plans',
    };
