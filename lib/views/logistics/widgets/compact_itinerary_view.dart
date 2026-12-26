import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/documents_badge.dart';
import '../../../core/utils/city_color_helper.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/utils/home_location_helper.dart';
import '../../../models/models.dart';
import '../../../state/trip_providers.dart';
import '../../day_planner/day_places.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';

/// The whole trip, one row a day in the color of the city you sleep in.
class CompactItineraryView extends ConsumerStatefulWidget {
  final Trip trip;
  final List<Stay> stays;
  final List<Flight> flights;
  final Map<DateTime, List<Activity>> activitiesByDay;
  final bool canEdit;
  final DateTime? today;

  /// The day that is in view first
  final DateTime? day;
  final Set<String> groupDays;
  final ValueChanged<DateTime>? onDayTap;
  final ValueChanged<Stay>? onStayTap;
  final ValueChanged<Flight>? onFlightTap;
  final void Function(DateTime checkIn, DateTime checkOut)? onAddStayForDates;

  const CompactItineraryView({
    super.key,
    required this.trip,
    required this.stays,
    required this.flights,
    required this.activitiesByDay,
    this.canEdit = true,
    this.today,
    this.day,
    this.groupDays = const {},
    this.onDayTap,
    this.onStayTap,
    this.onFlightTap,
    this.onAddStayForDates,
  });

  @override
  ConsumerState<CompactItineraryView> createState() =>
      _CompactItineraryViewState();
}

class _CompactItineraryViewState extends ConsumerState<CompactItineraryView> {
  final _rowOfDay = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showDay();
  }

  @override
  void didUpdateWidget(CompactItineraryView old) {
    super.didUpdateWidget(old);
    if (widget.day != old.day) _showDay();
  }

  void _showDay() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _rowOfDay.currentContext;
        final day = widget.day;
        if (row == null || day == null) return;
        if (isSameDay(day, widget.trip.startDate)) return;
        Scrollable.ensureVisible(row, alignment: .2);
      });

  @override
  Widget build(BuildContext context) {
    final days = widget.trip.daysList;
    final home = ref.watch(userHomeLocationProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          TideSpace.s4, TideSpace.s3, TideSpace.s4, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(children: [
            for (final (index, day) in days.indexed) ...[
              KeyedSubtree(
                key: widget.day != null && isSameDay(day, widget.day!)
                    ? _rowOfDay
                    : null,
                child: _row(context, day, index, home,
                    last: index == days.length - 1),
              ),
              const SizedBox(height: 6),
            ],
          ]),
        ),
      ),
    );
  }

  /// The city, flight or nothing that gives a day its color
  PlacePalette _palette(DateTime date, Stay? stay, Flight? flight) {
    if (stay != null) {
      return CityColorHelper.getStayPalette(
          stay: stay, allStaysInTrip: widget.stays);
    }
    if (flight != null) return PlacePalette.flight;
    final city = widget.trip.getCustomLocationsForDate(date)?.lastOrNull;
    return city == null || city.isEmpty
        ? PlacePalette.neutral
        : CityColorHelper.getPaletteForCity(city, allStaysInTrip: widget.stays);
  }

  InlineSpan? _clip(int documents) => documents == 0
      ? null
      : WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: DocumentsBadge(documents, inText: context.tide.inkMuted));

  /// "Sintra: Pena Palace, Moorish Castle"
  InlineSpan _plans(DateTime date, String? city) {
    final day = dayOf(date);
    final flights = [
      for (final flight in widget.flights)
        if (isSameDay(flight.departureTime, day)) flight,
    ]..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    final activities = [...?widget.activitiesByDay[day]]
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
    final places = [
      for (final place in widget.trip.getCustomLocationsForDate(day) ?? const <String>[])
        if (place.trim().isNotEmpty &&
            place.trim().toLowerCase() != city?.toLowerCase())
          place.trim(),
    ].join(', ');
    final plans = <InlineSpan>[
      for (final flight in flights)
        TextSpan(
            text: '${flightName(flight)}, '
                '${DateFormatters.time12.format(flight.departureTime)}',
            children: [?_clip(flight.documentCount)]),
      for (final activity in activities)
        TextSpan(
            text: activity.title, children: [?_clip(activity.documentCount)]),
    ];
    if (plans.isEmpty) {
      return TextSpan(text: places.isEmpty ? 'Nothing planned yet' : places);
    }
    return TextSpan(children: [
      if (places.isNotEmpty) TextSpan(text: '$places: '),
      for (final (index, plan) in plans.indexed) ...[
        if (index > 0) const TextSpan(text: ', '),
        plan,
      ],
    ]);
  }

  Widget _row(BuildContext context, DateTime date, int index, String? home,
      {required bool last}) {
    final c = context.tide;
    final number = index + 1;
    final sleep = sleepPlace(
      trip: widget.trip,
      date: date,
      dayIndex: index,
      stays: widget.stays,
      flights: widget.flights,
    );
    final inTheAir = sleep.flight != null ||
        sleep.stay?.type == StayType.overnightFlight ||
        sleep.stay?.overnightFlight != null;
    final flight = sleep.flight ?? sleep.stay?.overnightFlight;
    final isToday = widget.today != null && isSameDay(date, widget.today!);
    final missing = sleep.isMissing && !last;
    final title = inTheAir
        ? 'Overnight flight'
        : sleep.isMissing
            ? last
                ? 'Last day'
                : 'No stay yet'
            : HomeLocationHelper.formatForDisplay(sleep.title, home);
    final palette = _palette(date, sleep.stay, sleep.flight);
    final city =
        sleep.stay == null ? null : CityColorHelper.extractCityForStay(sleep.stay!);

    final stay = sleep.stay;
    final Widget? end = missing && widget.canEdit
        ? TextButton.icon(
            key: ValueKey('compact_add_stay_$number'),
            onPressed: () => widget.onAddStayForDates?.call(date,
                DateTime(date.year, date.month, date.day + 1)),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Stay'),
          )
        : stay != null && !inTheAir && widget.onStayTap != null
            ? IconButton(
                key: ValueKey('compact_stay_$number'),
                icon: const Icon(Icons.bed_outlined, size: 20),
                color: c.inkMuted,
                tooltip: 'Open ${stay.name}',
                onPressed: () => widget.onStayTap!(stay),
              )
            : flight != null && widget.onFlightTap != null
                ? IconButton(
                    key: ValueKey('compact_flight_$number'),
                    icon: const Icon(Icons.flight_rounded, size: 20),
                    color: c.inkMuted,
                    tooltip: 'Open ${flightName(flight)}',
                    onPressed: () => widget.onFlightTap!(flight),
                  )
                : null;

    return Material(
      key: ValueKey('compact_day_$number'),
      color: palette.tint(c),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TideRadius.control),
        side: isToday
            ? BorderSide(color: c.primary, width: 2)
            : palette == PlacePalette.neutral
                ? BorderSide(color: c.line)
                : BorderSide.none,
      ),
      child: InkWell(
        onTap: widget.onDayTap == null ? null : () => widget.onDayTap!(date),
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
              child: Row(children: [
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(44),
                  child: Column(children: [
                    Text('${date.day}',
                        style: TideText.heading.copyWith(color: c.ink)),
                    Text(DateFormatters.weekdayShort.format(date),
                        style: TideText.caption.copyWith(color: c.inkMuted)),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(
                          child: Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TideText.bodyStrong.copyWith(
                                  color: missing ? c.inkMuted : c.ink)),
                        ),
                        if (stay != null)
                          DocumentsBadge(stay.documentCount, inText: c.ink),
                      ]),
                      Text.rich(_plans(date, city),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TideText.detail.copyWith(color: c.inkMuted)),
                      if (widget.groupDays.contains(Trip.dateToKey(date)))
                        Text('Only the group travels',
                            style:
                                TideText.caption.copyWith(color: c.inkMuted)),
                    ],
                  ),
                ),
              ]),
            ),
          ),
          if (end != null)
            Padding(padding: const EdgeInsets.only(right: 4), child: end),
        ]),
      ),
    );
  }
}
