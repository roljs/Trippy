import 'dart:async';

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
import '../common/open_editors.dart';
import '../common/day_list.dart';
import '../common/trip_screen.dart';
import '../../state/assistant_flow_providers.dart';
import '../../state/guided_tour_providers.dart';
import '../onboarding/assistant_coach.dart';
import '../onboarding/start_screen.dart';
import '../dashboard/trip_editor.dart';
import '../onboarding/no_trip_view.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'day_checks.dart';
import 'day_header.dart';
import 'day_places.dart';
import 'day_suggestions.dart';
import 'day_timeline.dart';
import 'widgets/day_route_directions_dialog.dart';

/// Everything about one day of the trip
class _Day {
  final Trip trip;
  final DateTime date;
  final int index;
  final List<ScopedItem<Activity>> activities;
  final List<ScopedItem<Flight>> flights;
  final DayPlace wakeUp;
  final DayPlace sleep;
  final List<String> places;
  final String country;
  final List<Overlap> overlaps;
  final List<DaySuggestion> suggestions;

  const _Day._(
      this.trip,
      this.date,
      this.index,
      this.activities,
      this.flights,
      this.wakeUp,
      this.sleep,
      this.places,
      this.country,
      this.overlaps,
      this.suggestions);

  factory _Day(WidgetRef ref, Trip trip, DateTime date, int index) {
    final scoped = ref.watch(lensActivitiesByDayProvider)[date] ?? const [];
    final activities = [for (final s in scoped) s.item];
    final allFlights = [
      for (final s in ref.watch(lensScopedFlightsProvider)) s.item,
    ];
    final stays = [for (final s in ref.watch(lensScopedStaysProvider)) s.item];
    final during = flightsDuring(allFlights, date);
    final main = ref
        .watch(tripCountriesProvider)
        .where((d) => isSameDay(d.date, date))
        .firstOrNull
        ?.main;
    final country = main != null
        ? Country.nameOf(main)
        : LocationInferenceHelper.inferTargetCountryForDay(
      date: date,
      flights: allFlights,
      activities: [
        for (final s in ref.watch(lensScopedActivitiesProvider)) s.item,
      ],
      tripDestination: trip.destination,
    );
    final places = trip.getCustomLocationsForDate(date) ?? [country];
    final wakeUp = wakeUpPlace(
        trip: trip,
        date: date,
        dayIndex: index,
        stays: stays,
        flights: allFlights);
    final sleep = sleepPlace(
        trip: trip,
        date: date,
        dayIndex: index,
        stays: stays,
        flights: allFlights);
    final combined = ref.watch(participantLensProvider).isCombine;
    return _Day._(
      trip,
      date,
      index,
      scoped,
      [
        for (final s in ref.watch(lensScopedFlightsProvider))
          if (during.contains(s.item)) s,
      ],
      wakeUp,
      sleep,
      places,
      country,
      // Parties may do different things at the same time.
      overlapsIn(combined
          ? [
              for (final s in scoped)
                if (s.isOwnParty || s.isGroupItem) s.item,
            ]
          : activities),
      suggestionsFor(
        trip: trip,
        date: date,
        dayIndex: index,
        activities: activities,
        wakeUp: wakeUp,
        sleep: sleep,
        places: places,
        country: country,
        stays: stays,
        flights: allFlights,
      ),
    );
  }

  bool get isEmpty => activities.isEmpty && flights.isEmpty;
  int get fixes => DaySuggestions.fixes(overlaps, suggestions);

  /// Where the day begins, its activities, and where it ends
  int get stops =>
      2 +
      activities.fold(
          0,
          (sum, s) =>
              sum +
              (s.item.category == ActivityCategory.transport
                  ? 2
                  : s.item.locations.length > 1
                      ? s.item.locations.length
                      : 1));

  /// The city, if it is known
  String? get city {
    if (trip.getCustomLocationsForDate(date) case [final first, ...]) {
      return first;
    }
    final stay = sleep.stay ?? wakeUp.stay;
    return stay == null ? null : CityColorHelper.extractCityForStay(stay);
  }

  String get headline {
    final weekday = DateFormatters.dayOfWeek.format(date);
    return city == null ? weekday : '$weekday in $city';
  }

  /// When the first plan starts and the last one ends
  String get hours {
    if (activities.isEmpty) return 'No activities yet';
    final spans = [for (final s in activities) spanOf(s.item)];
    final start = spans.map((s) => s.start).reduce((a, b) => a < b ? a : b);
    final end = spans.map((s) => s.end).reduce((a, b) => a > b ? a : b);
    return 'Plans from ${DateFormatters.formatTimeString(timeOfMinutes(start))}'
        ' to ${DateFormatters.formatTimeString(timeOfMinutes(end))}';
  }
}

/// One day of the trip, hour by hour
class DayPlannerView extends ConsumerStatefulWidget {
  final ValueChanged<Activity>? onActivityTap;
  final ValueChanged<Stay>? onStayTap;
  final ValueChanged<Flight>? onFlightTap;

  const DayPlannerView(
      {super.key, this.onActivityTap, this.onStayTap, this.onFlightTap});

  @override
  ConsumerState<DayPlannerView> createState() => _DayPlannerViewState();
}

class _DayPlannerViewState extends ConsumerState<DayPlannerView> {
  final _scroll = ScrollController();
  late final Timer _clock;
  DateTime? _date;
  DateTime? _focused;
  bool _sideShown = true;

  /// The day opened at its plans, so that it stays where the user scrolls it.
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30),
        (_) => ref.invalidate(currentTimeProvider));
  }

  @override
  void dispose() {
    _clock.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _show(DateTime date) {
    setState(() {
      _date = _focused = date;
      _placed = false;
    });
    ref.read(focusedTripDateProvider.notifier).setDate(date);
  }

  /// The day that another screen asked for, or today, or the first.
  DateTime _choose(List<DateTime> days, DateTime now) {
    bool has(DateTime? day) => day != null && days.any((d) => isSameDay(d, day));
    final focused = ref.watch(focusedTripDateProvider);
    if (focused != null &&
        (_focused == null || !isSameDay(_focused!, focused)) &&
        // The days of a group come later than those of the trip
        has(focused)) {
      _focused = _date = focused;
      _placed = false;
    }
    if (!has(_date)) {
      _date = has(now) ? now : days.first;
      _placed = false;
    }
    return _date = days.firstWhere((d) => isSameDay(d, _date!));
  }

  /// Opens today at what goes on or comes next, other days at the first plan.
  int _opensAt(_Day day, int? now) {
    final spans = [
      for (final s in day.activities) spanOf(s.item),
      for (final s in day.flights) flightSpanOn(s.item, day.date),
    ];
    int first(Iterable<({int start, int end})> of, int otherwise) => of
        .map((s) => s.start)
        .fold<int?>(null, (a, b) => a == null || b < a ? b : a) ??
        otherwise;
    if (now == null) return first(spans, 8 * 60);
    if (spans.any((s) => s.start <= now && s.end > now)) return now;
    return first(spans.where((s) => s.start > now), now);
  }

  void _place(_Day day, int? now) {
    final target = ref.watch(dayPlannerScrollTargetMinuteProvider);
    if (target == null && _placed) return;
    final loaded = ref.watch(activeTripActivitiesProvider).hasValue &&
        ref.watch(activeTripFlightsProvider).hasValue &&
        ref.watch(activeTripStaysProvider).hasValue;
    final minute = target ?? _opensAt(day, now);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (target == null && _placed) return;
      _scroll.jumpTo(DayTimeline.offsetOf(minute)
          .clamp(0.0, _scroll.position.maxScrollExtent));
      if (loaded || target != null) _placed = true;
      if (target != null) {
        ref.read(dayPlannerScrollTargetMinuteProvider.notifier).setMinute(null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null) return const NoTripView();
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

    final now = ref.watch(currentTimeProvider);
    final date = _choose(days, now);
    final index = days.indexOf(date);
    final canEdit = ref.watch(canEditActiveTripProvider) &&
        !ref.watch(participantLensProvider).isPeek;
    final day = _Day(ref, trip, date, index);
    final today = isSameDay(date, now) ? now.hour * 60 + now.minute : null;
    _place(day, today);
    if (ref.read(openDayProvider) != date) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(openDayProvider.notifier).show(date);
      });
    }

    final home = ref.watch(userHomeLocationProvider);
    DayAnchors anchors({bool onHeader = false}) => DayAnchors(
          wakeUp: HomeLocationHelper.formatForDisplay(day.wakeUp.title, home),
          sleep: HomeLocationHelper.formatForDisplay(day.sleep.title, home),
          wakeUpDocuments: day.wakeUp.documentCount,
          sleepDocuments: day.sleep.documentCount,
          onWakeUp: _openPlace(day.wakeUp, canEdit, day,
              before: true),
          onSleep: _openPlace(day.sleep, canEdit, day),
          onHeader: onHeader,
        );

    final resumes = ref.watch(assistantProgressProvider) != null &&
        !ref.watch(isSampleProvider) &&
        !ref.watch(assistantCoachShownProvider);
    return LayoutBuilder(builder: (context, box) {
      final side = box.maxWidth >= 860 && _sideShown;
      final canHaveSide = box.maxWidth >= 860;
      final timeline = DayTimeline(
        date: date,
        activities: day.activities,
        flights: day.flights,
        controller: _scroll,
        canEdit: canEdit,
        now: today,
        top: _notes(day, window?.isExpandedGroupDate(date) ?? false,
            anchors: isWideWindow(context) && !side ? anchors() : null),
        empty: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: TideSpace.s4),
            child: EmptyState(
              icon: Icons.calendar_today_outlined,
              title:
                  'Nothing planned for ${DateFormatters.dayOfWeek.format(date)}',
              text: canEdit
                  ? 'Add a sight, a meal or a tour. Or leave the day free.'
                  : null,
              actions: [
                if (canEdit)
                  FilledButton.icon(
                    key: const ValueKey('day_add_activity'),
                    onPressed: () => openActivityEditor(context, date: date),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add activity'),
                  ),
              ],
            ),
          ),
        ),
        onActivityTap: (activity) => widget.onActivityTap == null
            ? openActivityEditor(context, activity: activity)
            : widget.onActivityTap!(activity),
        onFlightTap: _openFlight,
        onAdd: (time) => openActivityEditor(context, date: date, start: time),
      );
      return TripScreen(
        headline: day.headline,
        underHeadline: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(day.hours,
                maxLines: 1,
                style: TideText.detail
                    .copyWith(color: context.tide.onHeaderMuted)),
            const SizedBox(height: 6),
            anchors(onHeader: true),
          ],
        ),
        control: DayStrip(days: days, selected: date, onSelected: _show),
        controlWidth: 480,
        bar: _bar(context, day, days, now,
            canEdit: canEdit, canHaveSide: canHaveSide),
        // Above the hours, which open at the next plan and not at their top
        body: Column(children: [
          if (resumes)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: AssistantResumeCard(),
            ),
          Expanded(child: canHaveSide
            ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: timeline),
                if (side) SizedBox(width: 364, child: _side(day, canEdit, anchors())),
              ])
            : GestureDetector(
                key: const ValueKey('day_swipe'),
                behavior: HitTestBehavior.translucent,
                onHorizontalDragEnd: (details) {
                  final speed = details.primaryVelocity ?? 0;
                  final to = speed < -200
                      ? index + 1
                      : speed > 200
                          ? index - 1
                          : index;
                  if (to != index && to >= 0 && to < days.length) {
                    _show(days[to]);
                  }
                },
                child: timeline,
              )),
        ]),
      );
    });
  }

  VoidCallback? _openPlace(DayPlace place, bool canEdit, _Day day,
      {bool before = false}) {
    if (place.stay case final stay?) return () => _openStay(stay);
    if (place.flight case final flight?) return () => _openFlight(flight);
    if (!canEdit) return null;
    if (!place.isMissing || (before && day.index == 0)) {
      return () => openTripEditor(context, trip: day.trip);
    }
    final night = DateTime(
        day.date.year, day.date.month, day.date.day - (before ? 1 : 0));
    return () => openStayEditor(context,
        checkIn: night,
        checkOut: DateTime(night.year, night.month, night.day + 1));
  }

  void _openStay(Stay stay) => widget.onStayTap == null
      ? openStayEditor(context, stay: stay)
      : widget.onStayTap!(stay);

  void _openFlight(Flight flight) => widget.onFlightTap == null
      ? openFlightEditor(context, flight: flight)
      : widget.onFlightTap!(flight);

  /// The slim bar with the date and what can be done with the day
  Widget _bar(
      BuildContext context, _Day day, List<DateTime> days, DateTime now,
      {required bool canEdit, required bool canHaveSide}) {
    final c = context.tide;
    final sideShown = canHaveSide && _sideShown;
    return Material(
      color: c.background,
      shape: Border(bottom: BorderSide(color: c.line)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: DayListButton(
                key: const ValueKey('day_list_button'),
                label: DateFormatters.dayHeader.format(day.date),
                onTap: () => _pickDay(days, day.date),
              ),
            ),
          ),
          if (!isSameDay(day.date, now) && days.any((d) => isSameDay(d, now)))
            TideChip('Today',
                key: const ValueKey('day_today'), onTap: () => _show(now)),
          IconButton(
            key: const ValueKey('day_open_itinerary'),
            icon: const Icon(Icons.view_week_outlined),
            tooltip: 'Open in Itinerary',
            onPressed: () {
              ref.read(focusedTripDateProvider.notifier).setDate(day.date);
              ref
                  .read(itineraryViewModeProvider.notifier)
                  .setMode(ItineraryViewMode.full);
              ref.read(navigationProvider.notifier).openItinerary();
            },
          ),
          IconButton(
            key: const ValueKey('header_map_button'),
            icon: const Icon(Icons.directions_outlined),
            tooltip: 'Directions for the day, ${day.stops} stops',
            onPressed: () => _openDirections(day),
          ),
          CountedIconButton(
            key: const ValueKey('floating_suggestions_bulb'),
            icon: sideShown ? Icons.lightbulb : Icons.lightbulb_outline_rounded,
            tooltip: sideShown ? 'Hide suggestions' : 'Suggestions',
            count: day.fixes,
            onPressed: canHaveSide
                ? () => setState(() => _sideShown = !_sideShown)
                : () => _openSuggestions(day.date, day.index, canEdit),
          ),
        ]),
      ),
    );
  }

  Widget? _notes(_Day day, bool addedByGroup, {Widget? anchors}) {
    final start = day.trip.startDate;
    final tour = !ref.watch(welcomeTourCompletedProvider);
    final notes = [
      ?anchors,
      if (addedByGroup)
        NoteBanner(
          key: const ValueKey('day_planner_group_day_banner'),
          icon: Icons.groups_rounded,
          title: 'Group day',
          text: '${day.date.isBefore(start) ? 'Your trip starts on ${DateFormatters.dayHeader.format(start)}.' : 'Your trip ends on ${DateFormatters.dayHeader.format(day.trip.endDate)}.'}'
              ' This day is here because the group has plans.',
        ),
      if (tour)
        NoteBanner(
          key: const ValueKey('welcome_tour_banner'),
          icon: Icons.auto_awesome_outlined,
          title: 'New to Trippy?',
          text: 'Plan with your AI assistant, or try it by hand.',
          action: Wrap(spacing: 8, children: [
            TextButton(
              key: const ValueKey('welcome_tour_banner_start_button'),
              onPressed: () => StartScreen.open(context),
              child: const Text('Show me'),
            ),
            TextButton(
              key: const ValueKey('welcome_tour_banner_dismiss_button'),
              onPressed: () => ref
                  .read(welcomeTourCompletedProvider.notifier)
                  .setCompleted(true),
              child: const Text('No, thanks'),
            ),
          ]),
        ),
    ];
    if (notes.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(spacing: TideSpace.s2, children: notes),
    );
  }

  /// Suggestions, directions and the night, beside the timeline
  Widget _side(_Day day, bool canEdit, Widget anchors) => ListView(
        key: const ValueKey('day_side'),
        padding: const EdgeInsets.fromLTRB(8, 12, 16, 24),
        children: [
          TintPanel(
            icon: Icons.lightbulb_outline_rounded,
            title: 'Suggestions',
            end: day.fixes == 0 ? null : '${day.fixes} to fix',
            children: [
              DaySuggestions(
                overlaps: day.overlaps,
                suggestions: day.suggestions,
                canEdit: canEdit,
                onStep: (step) => _follow(step, day),
              ),
            ],
          ),
          const SizedBox(height: TideSpace.s3),
          TintPanel(
            icon: Icons.map_outlined,
            title: isSameDay(day.date, ref.read(currentTimeProvider))
                ? 'Today\'s route'
                : 'Route',
            children: [
              anchors,
              OutlinedButton.icon(
                onPressed: () => _openDirections(day),
                icon: const Icon(Icons.directions_outlined),
                label: Text('Directions, ${day.stops} stops'),
              ),
            ],
          ),
        ],
      );

  Future<void> _pickDay(List<DateTime> days, DateTime current) async {
    final picked = await pickTripDay(context, days, current);
    if (picked != null && mounted) _show(picked);
  }

  void _openSuggestions(DateTime date, int index, bool canEdit) => showEditor(
        context,
        (_) => Consumer(builder: (_, ref, _) {
          final trip = ref.watch(activeTripProvider);
          if (trip == null) return const SizedBox.shrink();
          final day = _Day(ref, trip, date, index);
          return SheetFrame(
            title: 'Suggestions for ${DateFormatters.dayOfWeek.format(date)}',
            children: [
              DaySuggestions(
                overlaps: day.overlaps,
                suggestions: day.suggestions,
                canEdit: canEdit,
                onStep: (step) => _follow(step, day),
              ),
            ],
          );
        }),
      );

  void _follow(SuggestionStep step, _Day day) {
    switch (step) {
      case EditPlan(:final activity):
        openActivityEditor(context, activity: activity);
      case AddMeal(:final title, :final start, :final end):
        openActivityEditor(context,
            date: day.date,
            title: title,
            category: ActivityCategory.dining,
            start: start,
            end: end,
            mealType: title.toLowerCase());
      case AddStay(:final checkIn, :final checkOut):
        openStayEditor(context, checkIn: checkIn, checkOut: checkOut);
      case SetTripStart():
        openTripEditor(context, trip: day.trip);
      case AddDayPlace(:final place):
        final country = day.country.trim().toLowerCase();
        attempt(
          context,
          () => ref.read(tripRepositoryProvider).updateDayLocations(
            day.trip.id,
            day.date,
            {
              ...day.places.where((p) => p.trim().toLowerCase() != country),
              place,
            }.toList(),
          ),
          failed: '$place could not be added',
          done: '$place added to ${DateFormatters.dayHeader.format(day.date)}',
        );
    }
  }

  void _openDirections(_Day day) {
    final home = ref.read(userHomeLocationProvider);
    DayRouteDirectionsDialog.show(
      context: context,
      trip: day.trip,
      date: day.date,
      dayNumber: day.index + 1,
      wakeUpTitle: HomeLocationHelper.formatForDisplay(day.wakeUp.title, home),
      wakeUpLocation: day.wakeUp.mapQuery((f) => f.arrivalAirport),
      sleepAtTitle: HomeLocationHelper.formatForDisplay(day.sleep.title, home),
      sleepAtLocation: day.sleep.mapQuery((f) => f.departureAirport),
      dayActivities: [for (final s in day.activities) s.item],
      configuredHomeAddress: home,
      repo: ref.read(tripRepositoryProvider),
    );
  }
}
