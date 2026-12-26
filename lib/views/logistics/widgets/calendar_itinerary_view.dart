import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/utils/city_color_helper.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/utils/location_inference_helper.dart';
import '../../../models/models.dart';
import '../../day_planner/day_places.dart';
import '../../plans/plan_parts.dart';
import '../../common/documents_badge.dart';
import '../../ui/ui.dart';

/// The months of the trip. A day shows the city you sleep in, how many plans
/// it has, and its flights. The stays and flights of the month are listed
/// below.
class CalendarItineraryView extends StatefulWidget {
  final Trip trip;
  final List<Stay> stays;
  final List<Flight> flights;
  final Map<DateTime, List<Activity>> activitiesByDay;
  final Set<String> expandedGroupDateKeys;
  final DateTime? today;

  /// The day whose month is in view first
  final DateTime? day;

  /// Who travels with a stay or flight, by its ID
  final Map<String, String> partyOf;
  final ValueChanged<Stay>? onStayTap;
  final ValueChanged<Flight>? onFlightTap;
  final ValueChanged<DateTime>? onDayTap;

  const CalendarItineraryView({
    super.key,
    required this.trip,
    required this.stays,
    required this.flights,
    required this.activitiesByDay,
    this.expandedGroupDateKeys = const {},
    this.today,
    this.day,
    this.partyOf = const {},
    this.onStayTap,
    this.onFlightTap,
    this.onDayTap,
  });

  @override
  State<CalendarItineraryView> createState() => _CalendarItineraryViewState();
}

class _CalendarItineraryViewState extends State<CalendarItineraryView> {
  late DateTime _month = _monthOf(widget.day ?? widget.trip.startDate);

  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  @override
  void didUpdateWidget(CalendarItineraryView old) {
    super.didUpdateWidget(old);
    final day = widget.day;
    if (day != null && day != old.day) _month = _monthOf(day);
    if (!_hasMonth(_month)) _month = _monthOf(widget.trip.startDate);
  }

  bool _hasMonth(DateTime month) =>
      !month.isBefore(_monthOf(widget.trip.startDate)) &&
      !month.isAfter(_monthOf(widget.trip.endDate));

  void _turn(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  bool _isTripDay(DateTime day) =>
      !day.isBefore(dayOf(widget.trip.startDate)) &&
      !day.isAfter(dayOf(widget.trip.endDate));

  /// What the traveler sees of the night after [day]
  ({String name, PlacePalette palette})? _night(DateTime day) {
    if (!_isTripDay(day)) return null;
    final stay = stayOnNight(widget.stays, day);
    if (stay != null &&
        stay.overnightFlight == null &&
        stay.type != StayType.overnightFlight) {
      final city = CityColorHelper.extractCityForStay(stay);
      return (
        name: city == null || city.isEmpty ? stay.name : city,
        palette: CityColorHelper.getStayPalette(
            stay: stay, allStaysInTrip: widget.stays),
      );
    }
    final flies = stay != null ||
        widget.flights.any((flight) =>
            !dayOf(flight.departureTime).isAfter(day) &&
            lastDayOf(flight).isAfter(day));
    return flies ? (name: 'In the air', palette: PlacePalette.flight) : null;
  }

  /// The places of a day other than the one of the night
  List<String> _places(DateTime day, String? sleepsIn) {
    final places = widget.trip.getCustomLocationsForDate(day) ??
        [
          if (sleepsIn == null)
            LocationInferenceHelper.inferTargetCountryForDay(
              date: day,
              flights: widget.flights,
              activities: widget.activitiesByDay[day] ?? const [],
              tripDestination: widget.trip.destination,
            ),
        ];
    final night = sleepsIn?.toLowerCase();
    return [
      for (final place in places)
        if (place.trim().isNotEmpty && place.trim().toLowerCase() != night)
          place.trim(),
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= kWideWindow;
        final blanks = _month.weekday % 7;
        final days = DateTime(_month.year, _month.month + 1, 0).day;
        final weeks = ((blanks + days) / 7).ceil();
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 16 : 6, 0, wide ? 16 : 6, 96),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _monthBar(context),
                  Row(children: [
                    for (final day in wide
                        ? const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
                        : const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(day,
                              textAlign: TextAlign.center,
                              style: TideText.caption
                                  .copyWith(color: context.tide.inkMuted)),
                        ),
                      ),
                  ]),
                  for (var week = 0; week < weeks; week++)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < 7; i++)
                            Expanded(
                              child: _day(
                                  context,
                                  DateTime(_month.year, _month.month,
                                      week * 7 + i - blanks + 1),
                                  wide: wide),
                            ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 0 : 10),
                    child: _plansOfMonth(context),
                  ),
                ],
              ),
            ),
          ),
        );
      });

  Widget _monthBar(BuildContext context) {
    final before = DateTime(_month.year, _month.month - 1);
    final after = DateTime(_month.year, _month.month + 1);
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 4),
      child: Row(children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(DateFormatters.monthYear.format(_month),
                style: TideText.subhead.copyWith(color: context.tide.ink)),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          tooltip: DateFormatters.monthYear.format(before),
          onPressed: _hasMonth(before) ? () => _turn(-1) : null,
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          tooltip: DateFormatters.monthYear.format(after),
          onPressed: _hasMonth(after) ? () => _turn(1) : null,
        ),
      ]),
    );
  }

  Widget _day(BuildContext context, DateTime date, {required bool wide}) {
    final c = context.tide;
    final inMonth = date.month == _month.month;
    if (!inMonth || !_isTripDay(date)) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(inMonth ? '${date.day}' : '',
              textAlign: TextAlign.center,
              style: TideText.label
                  .copyWith(color: c.inkMuted, fontWeight: FontWeight.w400)),
        ),
      );
    }

    final key = Trip.dateToKey(date);
    final isToday = widget.today != null && isSameDay(date, widget.today!);
    final isGroup = widget.expandedGroupDateKeys.contains(key);
    final night = _night(date);
    final others = _places(date, night?.name);
    final plans = widget.activitiesByDay[date]?.length ?? 0;
    final flights = [
      for (final flight in widget.flights)
        if (isSameDay(flight.departureTime, date) ||
            isSameDay(flight.arrivalTime, date))
          flight,
    ];
    bool sameNight(int offset) {
      final day = DateTime(date.year, date.month, date.day + offset);
      return day.month == _month.month && _night(day)?.name == night?.name;
    }

    final caption = TideText.caption.copyWith(color: c.inkMuted);
    final scale = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      label: [
        DateFormatters.dayHeader.format(date),
        if (night != null) 'night: ${night.name}',
        ...others,
        '$plans ${plans == 1 ? 'activity' : 'activities'}',
        if (flights.isNotEmpty) flights.map(flightName).join(', '),
        if (isGroup) 'group day',
      ].join(', '),
      excludeSemantics: true,
      child: Stack(children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(1.5),
            child: Material(
              color: isGroup ? Colors.transparent : c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TideRadius.small),
                side: isToday
                    ? BorderSide(color: c.primary, width: 2)
                    : isGroup
                        ? BorderSide(color: c.lineStrong, width: 1.5)
                        : BorderSide.none,
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: wide ? 116 : 88),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${date.day}',
                    style: TideText.label
                        .copyWith(color: isToday ? c.primary : c.ink)),
                SizedBox(
                  height: scale.scale(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(others.join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: caption),
                  ),
                ),
                if (night == null)
                  SizedBox(
                    height: scale.scale(22) + 5,
                    child: isGroup
                        ? Text('Group',
                            key: ValueKey('calendar_group_day_badge_$key'),
                            style: caption)
                        : null,
                  )
                else
                  _band(context, night,
                      key: ValueKey('calendar_night_$key'),
                      height: scale.scale(22),
                      starts: date.weekday == DateTime.sunday || !sameNight(-1),
                      ends: date.weekday == DateTime.saturday || !sameNight(1)),
                SizedBox(
                  height: scale.scale(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: Row(children: [
                      if (plans > 0)
                        Flexible(
                          child: Text(
                              wide
                                  ? '$plans ${plans == 1 ? 'plan' : 'plans'}'
                                  : '$plans',
                              maxLines: 1,
                              style: caption),
                        ),
                      const Spacer(),
                      if (flights.isNotEmpty)
                        Icon(PlanKind.flight.icon,
                            key: ValueKey('calendar_flight_icon_$key'),
                            size: 14,
                            color: c.onFlight),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ValueKey('calendar_day_$key'),
              borderRadius: BorderRadius.circular(TideRadius.small),
              onTap: widget.onDayTap == null
                  ? null
                  : () => widget.onDayTap!(date),
            ),
          ),
        ),
      ]),
    );
  }

  /// The city of the night, joined with that of the days around it
  Widget _band(BuildContext context, ({String name, PlacePalette palette}) night,
      {required Key key,
      required double height,
      required bool starts,
      required bool ends}) {
    final c = context.tide;
    return Padding(
      padding: EdgeInsets.only(left: starts ? 3 : 0, right: ends ? 3 : 0),
      child: ClipRRect(
        borderRadius: BorderRadius.horizontal(
            left: Radius.circular(starts ? 4 : 0),
            right: Radius.circular(ends ? 4 : 0)),
        child: Column(children: [
          Container(
            key: key,
            height: height,
            color: night.palette.tint(c),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(night.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TideText.caption.copyWith(
                    color: night.palette == PlacePalette.flight
                        ? c.onFlight
                        : c.ink,
                    fontWeight: FontWeight.w600)),
          ),
          Container(height: 5, color: night.palette.strong(c)),
        ]),
      ),
    );
  }

  Widget _plansOfMonth(BuildContext context) {
    final next = DateTime(_month.year, _month.month + 1);
    final stays = [
      for (final stay in widget.stays)
        if (stay.overnightFlight == null &&
            stay.type != StayType.overnightFlight &&
            dayOf(stay.checkInDate).isBefore(next) &&
            !dayOf(stay.checkOutDate).isBefore(_month))
          stay,
    ]..sort((a, b) => a.checkInDate.compareTo(b.checkInDate));
    final flights = [
      for (final flight in widget.flights)
        if (dayOf(flight.departureTime).isBefore(next) &&
            !dayOf(flight.arrivalTime).isBefore(_month))
          flight,
    ]..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    if (stays.isEmpty && flights.isEmpty) return const SizedBox.shrink();

    String detail(String id, String text) =>
        [?widget.partyOf[id], text].join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: TideSpace.s3),
      GroupTitle(stays.isEmpty
          ? 'Flights'
          : flights.isEmpty
              ? 'Stays'
              : 'Stays and flights'),
      const SizedBox(height: TideSpace.s2),
      RowBlock(children: [
        for (final stay in stays)
          RowEntry(
            key: ValueKey('calendar_stay_${stay.id}'),
            leading: const KindIcon(PlanKind.stay, size: 36),
            title: stay.name,
            titleTag: DocumentsBadge(stay.documentCount),
            subtitle: detail(
                stay.id,
                '${DateFormatters.shortDate.format(stay.checkInDate)} – '
                '${DateFormatters.shortDate.format(stay.checkOutDate)}, '
                '${nightsText(max(1, stay.nights))}'),
            onTap: widget.onStayTap == null
                ? null
                : () => widget.onStayTap!(stay),
          ),
        for (final flight in flights)
          RowEntry(
            key: ValueKey('calendar_flight_${flight.id}'),
            leading: const KindIcon(PlanKind.flight, size: 36),
            title: flightName(flight),
            titleTag: DocumentsBadge(flight.documentCount),
            subtitle: detail(
                flight.id,
                '${DateFormatters.shortDate.format(flight.departureTime)}, '
                '${DateFormatters.time12.format(flight.departureTime)}, '
                '${flight.departureAirport} to ${flight.arrivalAirport}'),
            onTap: widget.onFlightTap == null
                ? null
                : () => widget.onFlightTap!(flight),
          ),
      ]),
    ]);
  }
}
