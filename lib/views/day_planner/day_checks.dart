import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/location_inference_helper.dart';
import '../../models/models.dart';
import 'day_places.dart';

const minutesOfDay = 24 * 60;

/// Until then, an activity that ends before it starts ends on the next day.
const _lateNight = 6 * 60;

int minutesOf(String time) {
  final parts = time.split(':');
  final hour = int.tryParse(parts.first.trim());
  final minute = parts.length > 1 ? int.tryParse(parts[1].trim()) : null;
  return hour == null || minute == null ? 12 * 60 : hour * 60 + minute;
}

String timeOfMinutes(int minutes) =>
    '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// When an activity starts and ends, in minutes of its day. The end is after
/// midnight for one that ends in the night, and an hour after the start for
/// one without an end.
({int start, int end}) spanOf(Activity activity) {
  final start = minutesOf(activity.startTime);
  if (activity.endTime?.trim().isNotEmpty ?? false) {
    final end = minutesOf(activity.endTime!);
    if (end > start) return (start: start, end: end);
    if (end < start && end <= _lateNight) {
      return (start: start, end: end + minutesOfDay);
    }
  }
  return (start: start, end: start + 60);
}

/// Activities at the same time
class Overlap {
  final List<Activity> activities;
  final int start;
  final int end;

  Overlap(this.activities)
      : start = activities.map((a) => spanOf(a).start).reduce(min),
        end = activities.map((a) => spanOf(a).end).reduce(max);
}

List<Overlap> overlapsIn(List<Activity> activities) {
  final sorted = [...activities]
    ..sort((a, b) => spanOf(a).start.compareTo(spanOf(b).start));
  final groups = <List<Activity>>[];
  var until = -1;
  for (final activity in sorted) {
    final span = spanOf(activity);
    if (span.start < until) {
      groups.last.add(activity);
    } else {
      groups.add([activity]);
    }
    until = max(until, span.end);
  }
  return [
    for (final group in groups)
      if (group.length > 1) Overlap(group),
  ];
}

/// Something about a day that the user may want to change
class DaySuggestion {
  final String id;
  final IconData icon;
  final String title;
  final String text;

  /// The label of the button
  final String action;

  /// It breaks the plan. The others are ideas.
  final bool isFix;
  final SuggestionStep step;

  const DaySuggestion(this.id, this.icon, this.title, this.text, this.action,
      this.step,
      {this.isFix = false});
}

/// What the button of a suggestion does
sealed class SuggestionStep {
  const SuggestionStep();
}

class EditPlan extends SuggestionStep {
  final Activity activity;
  const EditPlan(this.activity);
}

class AddMeal extends SuggestionStep {
  final String title;
  final TimeOfDay start;
  final TimeOfDay end;
  const AddMeal(this.title, this.start, this.end);
}

class AddStay extends SuggestionStep {
  final DateTime checkIn;
  final DateTime checkOut;
  const AddStay(this.checkIn, this.checkOut);
}

class SetTripStart extends SuggestionStep {
  const SetTripStart();
}

class AddDayPlace extends SuggestionStep {
  final String place;
  const AddDayPlace(this.place);
}

const _meals = [
  (
    title: 'Breakfast',
    icon: Icons.free_breakfast_outlined,
    words: ['breakfast', 'desayuno'],
    from: 6 * 60,
    to: 11 * 60,
    start: TimeOfDay(hour: 8, minute: 30),
    end: TimeOfDay(hour: 9, minute: 30),
  ),
  (
    title: 'Lunch',
    icon: Icons.restaurant_rounded,
    words: ['lunch', 'almuerzo', 'comida'],
    from: 11 * 60 + 30,
    to: 16 * 60,
    start: TimeOfDay(hour: 13, minute: 0),
    end: TimeOfDay(hour: 14, minute: 15),
  ),
  (
    title: 'Dinner',
    icon: Icons.dinner_dining_outlined,
    words: ['dinner', 'cena'],
    from: 17 * 60,
    to: minutesOfDay,
    start: TimeOfDay(hour: 19, minute: 30),
    end: TimeOfDay(hour: 21, minute: 0),
  ),
];

/// What to fix on a day, then ideas. Overlaps are in [overlapsIn].
List<DaySuggestion> suggestionsFor({
  required Trip trip,
  required DateTime date,
  required int dayIndex,
  required List<Activity> activities,
  required DayPlace wakeUp,
  required DayPlace sleep,
  required List<String> places,
  required String country,
  required List<Stay> stays,
  required List<Flight> flights,
}) {
  final before = DateTime(date.year, date.month, date.day - 1);
  final after = DateTime(date.year, date.month, date.day + 1);
  return [
    if (wakeUp.isMissing)
      dayIndex == 0
          ? const DaySuggestion(
              'start',
              Icons.trip_origin_rounded,
              'The trip has no starting place',
              'Used for directions on the first day',
              'Set place',
              SetTripStart(),
              isFix: true)
          : DaySuggestion(
              'wake_up',
              Icons.bed_outlined,
              'No stay for the night before',
              'Night of ${DateFormatters.dayHeader.format(before)}',
              'Add stay',
              AddStay(before, date),
              isFix: true),
    if (sleep.isMissing)
      DaySuggestion(
          'sleep',
          Icons.bedtime_outlined,
          'No stay for tonight',
          'Night of ${DateFormatters.dayHeader.format(date)}',
          'Add stay',
          AddStay(date, after),
          isFix: true),
    for (final activity in activities) ...[
      if (activity.endTime?.trim().isEmpty ?? true)
        DaySuggestion(
            'end_time_${activity.id}',
            Icons.schedule_rounded,
            '${activity.title} has no end time',
            'It is shown as one hour',
            'Set time',
            EditPlan(activity),
            isFix: true),
      if (activity.category == ActivityCategory.transport)
        ?_routeProblem(activity),
    ],
    for (final meal in _meals)
      if (!activities.any((a) => _isMeal(a, meal.title, meal.words, meal.from, meal.to)))
        DaySuggestion(
            meal.title.toLowerCase(),
            meal.icon,
            meal.title,
            'Around ${DateFormatters.time12.format(DateTime(2000, 1, 1, meal.start.hour, meal.start.minute))}',
            'Add',
            AddMeal(meal.title, meal.start, meal.end)),
    ..._missingPlaces(trip, activities, places, country, stays, flights),
  ];
}

bool _isMeal(
    Activity activity, String meal, List<String> words, int from, int to) {
  final tagged = activity.mealType ?? '';
  if (tagged.isNotEmpty) return tagged.toLowerCase() == meal.toLowerCase();
  final title = activity.title.toLowerCase();
  if (words.any(title.contains)) return true;
  final start = minutesOf(activity.startTime);
  return activity.category == ActivityCategory.dining &&
      start >= from &&
      start <= to;
}

DaySuggestion? _routeProblem(Activity activity) {
  final noFrom = activity.effectiveFromLocation?.trim().isEmpty ?? true;
  final noTo = activity.effectiveToLocation?.trim().isEmpty ?? true;
  if (!noFrom && !noTo) return null;
  final what = noFrom && noTo
      ? 'start and destination'
      : noFrom
          ? 'start'
          : 'destination';
  return DaySuggestion(
      'route_${activity.id}',
      Icons.alt_route_rounded,
      '${activity.title} has no $what',
      'Needed for directions',
      noFrom && noTo ? 'Set places' : 'Set place',
      EditPlan(activity),
      isFix: true);
}

Iterable<DaySuggestion> _missingPlaces(
    Trip trip,
    List<Activity> activities,
    List<String> places,
    String country,
    List<Stay> stays,
    List<Flight> flights) {
  final known = [
    for (final place in places)
      if (place.trim().isNotEmpty &&
          place.trim().toLowerCase() != country.trim().toLowerCase())
        place.trim().toLowerCase(),
  ];
  final missing = <String, Activity>{};
  for (final activity in activities) {
    final location = activity.location?.trim() ?? '';
    if (location.isEmpty) continue;
    final city = LocationInferenceHelper.extractCityCandidate(location,
            defaultCountry: country,
            trip: trip,
            stays: stays,
            flights: flights) ??
        '';
    final name = city.toLowerCase();
    // An address with a number is a street, not a city.
    if (city.isEmpty ||
        city.contains(RegExp(r'\d')) ||
        known.any((k) => name.contains(k) || k.contains(name))) {
      continue;
    }
    missing.putIfAbsent(city, () => activity);
  }
  return [
    for (final MapEntry(key: city, value: activity) in missing.entries)
      DaySuggestion(
          'place_$city',
          Icons.add_location_alt_outlined,
          'Add $city to the day\'s places',
          '${activity.title} is there',
          'Add',
          AddDayPlace(city)),
  ];
}
