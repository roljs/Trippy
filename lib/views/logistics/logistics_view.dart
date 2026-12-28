import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/city_color_helper.dart';
import '../../core/utils/countries.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/home_location_helper.dart';
import '../../core/utils/location_inference_helper.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_countries.dart';
import '../../state/trip_providers.dart';
import '../common/day_list.dart';
import '../common/open_editors.dart';
import '../common/trip_screen.dart';
import '../dashboard/trip_editor.dart';
import '../day_planner/day_places.dart';
import '../onboarding/no_trip_view.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'widgets/calendar_itinerary_view.dart';
import 'widgets/check_countries_sheet.dart';
import 'widgets/compact_itinerary_view.dart';
import 'widgets/day_column_widget.dart';
import 'widgets/manage_day_locations_dialog.dart';
import 'widgets/map_itinerary_view.dart';
import 'widgets/trip_board.dart';
import 'widgets/trip_numbers_dialog.dart';

/// The Itinerary: the whole trip as a board, in short, as a calendar or on
/// the map.
class LogisticsView extends ConsumerStatefulWidget {
  final void Function([DateTime? initialDate])? onOpenAddActivity;
  final ValueChanged<Activity>? onActivityTap;
  final ValueChanged<Stay>? onStayTap;
  final ValueChanged<Flight>? onFlightTap;
  final void Function(DateTime checkIn, DateTime checkOut)? onAddStayForDates;

  const LogisticsView({
    super.key,
    this.onOpenAddActivity,
    this.onActivityTap,
    this.onStayTap,
    this.onFlightTap,
    this.onAddStayForDates,
  });

  @override
  ConsumerState<LogisticsView> createState() => _LogisticsViewState();
}

class _LogisticsViewState extends ConsumerState<LogisticsView> {
  /// The day of the bar, which every view starts from
  DateTime? _day;
  DateTime? _focused;

  DateTime _choose(List<DateTime> days, DateTime now) {
    bool has(DateTime? day) => day != null && days.any((d) => isSameDay(d, day));
    final focused = ref.watch(focusedTripDateProvider);
    if (focused != null &&
        (_focused == null || !isSameDay(_focused!, focused))) {
      _focused = focused;
      if (has(focused)) _day = focused;
    }
    if (!has(_day)) _day = has(now) ? now : days.first;
    return _day = days.firstWhere((d) => isSameDay(d, _day!));
  }

  void _openDay(DateTime date) {
    ref.read(focusedTripDateProvider.notifier).setDate(date);
    ref.read(navigationProvider.notifier).openDay(date);
  }

  void _openStay(Stay stay) => widget.onStayTap == null
      ? openStayEditor(context, stay: stay)
      : widget.onStayTap!(stay);

  void _openFlight(Flight flight) => widget.onFlightTap == null
      ? openFlightEditor(context, flight: flight)
      : widget.onFlightTap!(flight);

  void _openActivity(Activity activity) => widget.onActivityTap == null
      ? openActivityEditor(context, activity: activity)
      : widget.onActivityTap!(activity);

  void _addActivity(DateTime date) => widget.onOpenAddActivity == null
      ? openActivityEditor(context, date: date)
      : widget.onOpenAddActivity!(date);

  void _addStay(DateTime checkIn, DateTime checkOut) =>
      widget.onAddStayForDates == null
          ? openStayEditor(context, checkIn: checkIn, checkOut: checkOut)
          : widget.onAddStayForDates!(checkIn, checkOut);

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null) return const NoTripView();

    final lens = ref.watch(participantLensProvider);
    final canEdit = ref.watch(canEditActiveTripProvider) && !lens.isPeek;
    final window = ref.watch(lensEffectiveDateWindowProvider);
    final days = window?.daysList ?? trip.daysList;
    if (days.isEmpty) {
      return TripScreen(
        headline: trip.title,
        body: EmptyState(
          icon: Icons.calendar_today_outlined,
          title: 'This trip has no days',
          text: 'Check its start and end date.',
          actions: [
            FilledButton(
                onPressed: () => openTripEditor(context, trip: trip),
                child: const Text('Trip details & notes')),
          ],
        ),
      );
    }

    final scopedStays = ref.watch(lensScopedStaysProvider);
    final scopedFlights = ref.watch(lensScopedFlightsProvider);
    final stays = [for (final s in scopedStays) s.item];
    final flights = [for (final s in scopedFlights) s.item];
    final activitiesByDay = {
      for (final MapEntry(:key, :value)
          in ref.watch(lensActivitiesByDayProvider).entries)
        key: [for (final s in value) s.item],
    };
    final shownTrip = window == null
        ? trip
        : trip.copyWith(startDate: window.startDate, endDate: window.endDate);
    final groupDays = window?.expandedGroupDateKeys ?? const <String>{};
    final now = ref.watch(currentTimeProvider);
    final day = _choose(days, now);
    final mode = ref.watch(itineraryViewModeProvider);
    final hasBar =
        mode == ItineraryViewMode.full || mode == ItineraryViewMode.compact;

    void numbers() => showTripInNumbers(context,
        trip: shownTrip,
        stays: stays,
        flights: flights,
        activitiesByDay: activitiesByDay);

    final Widget body = switch (mode) {
      ItineraryViewMode.full => _board(
          trip: trip,
          days: days,
          day: day,
          now: now,
          stays: stays,
          flights: flights,
          activitiesByDay: activitiesByDay,
          groupDays: groupDays,
          canEdit: canEdit,
        ),
      ItineraryViewMode.compact => CompactItineraryView(
          trip: shownTrip,
          stays: stays,
          flights: flights,
          activitiesByDay: activitiesByDay,
          canEdit: canEdit,
          today: now,
          day: day,
          groupDays: groupDays,
          onDayTap: _openDay,
          onStayTap: _openStay,
          onFlightTap: _openFlight,
          onAddStayForDates: _addStay,
        ),
      ItineraryViewMode.calendar => CalendarItineraryView(
          trip: shownTrip,
          stays: stays,
          flights: flights,
          activitiesByDay: activitiesByDay,
          expandedGroupDateKeys: groupDays,
          today: now,
          day: day,
          partyOf: {
            for (final s in scopedStays)
              if (s.isGroupItem || !s.isOwnParty) s.item.id: s.partyName,
            for (final s in scopedFlights)
              if (s.isGroupItem || !s.isOwnParty) s.item.id: s.partyName,
          },
          onStayTap: _openStay,
          onFlightTap: _openFlight,
          onDayTap: _openDay,
        ),
      ItineraryViewMode.map => MapItineraryView(
          trip: shownTrip,
          stays: stays,
          flights: flights,
          activitiesByDay: activitiesByDay,
          onStayTap: _openStay,
          onFlightTap: _openFlight,
        ),
    };

    final dayNumber = days.indexOf(day) + 1;
    return TripScreen(
      startsOpen: false,
      headline: days.length == 1
          ? DateFormatters.dayHeader.format(days.first)
          : '${days.length} days',
      control: Segments<ItineraryViewMode>(
        key: const ValueKey('itinerary_mode'),
        items: const {
          ItineraryViewMode.full: 'Full',
          ItineraryViewMode.compact: 'Compact',
          ItineraryViewMode.calendar: 'Calendar',
          ItineraryViewMode.map: 'Map',
        },
        selected: mode,
        onHeader: true,
        onChanged: ref.read(itineraryViewModeProvider.notifier).setMode,
      ),
      bar: !hasBar
          ? null
          : _withCheck(Material(
              color: context.tide.background,
              shape: Border(bottom: BorderSide(color: context.tide.line)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
                child: Row(children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DayListButton(
                        key: const ValueKey('itinerary_day_list_button'),
                        label:
                            'Day $dayNumber, ${DateFormatters.dayHeader.format(day)}',
                        onTap: () async {
                          final picked = await pickTripDay(context, days, day);
                          if (picked != null && mounted) {
                            setState(() => _day = picked);
                          }
                        },
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('itinerary_numbers'),
                    icon: const Icon(Icons.insights_rounded),
                    tooltip: 'Trip in numbers',
                    onPressed: numbers,
                  ),
                ]),
              ),
            )),
      body: body,
    );
  }

  Widget _withCheck(Widget bar) => !ref.watch(countriesNeedCheckProvider)
      ? bar
      : Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: CheckCountriesNote(),
          ),
          bar,
        ]);

  Widget _board({
    required Trip trip,
    required List<DateTime> days,
    required DateTime day,
    required DateTime now,
    required List<Stay> stays,
    required List<Flight> flights,
    required Map<DateTime, List<Activity>> activitiesByDay,
    required Set<String> groupDays,
    required bool canEdit,
  }) {
    final home = ref.watch(userHomeLocationProvider);
    final allActivities = [for (final list in activitiesByDay.values) ...list];
    final countries = ref.watch(tripCountriesProvider);
    String? place(String? of) => of == null || of.trim().isEmpty
        ? null
        : HomeLocationHelper.formatForDisplay(of, home);

    return TripBoard(
      days: days,
      stays: stays,
      flights: flights,
      start: place(trip.startLocation),
      finish: place(trip.endLocation),
      day: day,
      onDayShown: (day) => setState(() => _day = day),
      onStayTap: _openStay,
      onFlightTap: _openFlight,
      onEditEnds: canEdit ? () => openTripEditor(context, trip: trip) : null,
      onAddStay: canEdit ? _addStay : null,
      column: (date, index) {
        final stay = stayOnNight(stays, date);
        final city =
            stay == null ? null : CityColorHelper.extractCityForStay(stay);
        final known = countries.where((d) => isSameDay(d.date, date)).firstOrNull;
        final shown = [
          ...?known?.names,
          if (known?.places.isEmpty ?? true)
            if (city != null && city.isNotEmpty)
              city
            else if (known?.main == null)
              LocationInferenceHelper.inferTargetCountryForDay(
                date: date,
                flights: flights,
                activities: allActivities,
                tripDestination: trip.destination,
              ),
        ];
        final activities = activitiesByDay[date] ?? const <Activity>[];
        return DayColumnWidget(
          date: date,
          dayNumber: index + 1,
          activities: activities,
          flights: [
            for (final flight in flights)
              if (isSameDay(flight.departureTime, date)) flight,
          ],
          // A town may have the name of its country
          locations: shown.toSet().toList(),
          canEdit: canEdit,
          isToday: isSameDay(date, now),
          isExpandedGroupDate: groupDays.contains(Trip.dateToKey(date)),
          onAddActivity: _addActivity,
          onActivityTap: _openActivity,
          onFlightTap: _openFlight,
          onPlanDay: () => _openDay(date),
          onManageLocations: canEdit && known != null
              ? () => showDialog(
                    context: context,
                    builder: (_) => ManageDayLocationsDialog(
                      day: known,
                      visits: visitsOf(countries),
                      canUseForNextDays: countries
                          .skip(countries.indexOf(known) + 1)
                          .take(1)
                          .any((d) => d.main == known.main),
                      suggestions:
                          _placesOf(trip, date, activities, stays, flights),
                      onSave: (result) => _savePlaces(trip, countries, date, result),
                    ),
                  )
              : null,
        );
      },
    );
  }

  Future<void> _savePlaces(Trip trip, List<DayCountries> countries,
      DateTime date, DayPlacesResult result) {
    final changed = result.main == null
        ? const <DateTime, List<String>>{}
        : countriesToSave(countries,
            date: date,
            main: result.main!,
            others: result.others,
            nextDays: result.nextDays);
    return attempt(
        context,
        () => ref.read(tripRepositoryProvider).updateDayCountries(
          trip.id,
          changed,
          places: {
            // Names of countries among the places became countries
            for (final day in countries)
              if (changed.containsKey(day.date)) day.date: day.places,
            date: [
              // Without a main country, others are only names
              if (result.main == null)
                for (final code in result.others) Country.nameOf(code),
              ...result.places,
            ],
          },
        ),
        failed: 'The places could not be saved',
      );
  }

  /// The cities that the plans of a day are in
  static List<String> _placesOf(Trip trip, DateTime date,
      List<Activity> activities, List<Stay> stays, List<Flight> flights) {
    final country = LocationInferenceHelper.inferTargetCountryForDay(
        date: date,
        flights: flights,
        activities: const [],
        tripDestination: trip.destination);
    final found = <String, String>{};
    void add(String? place) {
      final name = place?.trim() ?? '';
      if (name.isEmpty || name.contains(RegExp(r'\d'))) return;
      found.putIfAbsent(name.toLowerCase(), () => name);
    }

    final stay = stayOnNight(stays, date);
    if (stay != null) add(CityColorHelper.extractCityForStay(stay));
    for (final activity in activities) {
      for (final place in {activity.location ?? '', ...activity.locations}) {
        if (place.trim().isEmpty) continue;
        add(LocationInferenceHelper.extractCityCandidate(place,
            defaultCountry: country,
            trip: trip,
            stays: stays,
            flights: flights));
      }
    }
    return found.values.take(6).toList();
  }
}
