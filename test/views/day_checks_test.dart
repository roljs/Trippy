import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/day_planner/day_checks.dart';
import 'package:trippy/views/day_planner/day_places.dart';

void main() {
  final date = DateTime(2027, 5, 3);
  final trip = Trip(
      id: 't',
      title: 'T',
      destination: 'Portugal',
      startDate: DateTime(2027, 5, 2),
      endDate: DateTime(2027, 5, 8),
      ownerId: 'ann',
      inviteCode: 'T',
      members: const {'ann': MemberRole.owner},
      createdAt: DateTime(2027),
      updatedAt: DateTime(2027));

  Activity plan(String title, String start, String? end,
          {ActivityCategory category = ActivityCategory.attraction,
          String? location,
          String? meal}) =>
      Activity(
          id: title,
          tripId: 't',
          title: title,
          date: date,
          startTime: start,
          endTime: end,
          category: category,
          location: location,
          mealType: meal);

  List<DaySuggestion> suggest(List<Activity> plans,
          {bool noStay = false, int day = 1}) =>
      suggestionsFor(
          trip: trip,
          date: date,
          dayIndex: day,
          activities: plans,
          wakeUp: noStay
              ? const DayPlace.missing('Nothing')
              : const DayPlace('Alfama House'),
          sleep: const DayPlace('Alfama House'),
          places: const ['Lisbon'],
          country: 'Portugal',
          stays: const [],
          flights: const []);

  test('a plan ends when it says, in the night, or after an hour', () {
    expect(spanOf(plan('a', '09:00', '10:30')), (start: 540, end: 630));
    expect(spanOf(plan('a', '09:00', null)), (start: 540, end: 600));
    expect(spanOf(plan('a', '22:00', '01:30')), (start: 1320, end: 1530));
    // Neither the same day nor a night
    expect(spanOf(plan('a', '14:00', '09:00')), (start: 840, end: 900));
  });

  test('plans at the same time are found as one group', () {
    final overlaps = overlapsIn([
      plan('c', '11:30', '12:30'),
      plan('a', '09:00', '12:00'),
      plan('b', '10:00', '11:00'),
      plan('d', '12:30', '13:00'),
    ]);
    expect(overlaps, hasLength(1));
    expect([for (final a in overlaps.single.activities) a.id],
        ['a', 'b', 'c']);
    expect((overlaps.single.start, overlaps.single.end), (540, 750));
  });

  test('what breaks the plan comes before ideas', () {
    final all = suggest([
      plan('Tram', '09:00', null,
          category: ActivityCategory.transport, location: null),
    ], noStay: true);
    final fixes = all.takeWhile((s) => s.isFix).toList();
    expect([for (final s in fixes) s.id],
        ['wake_up', 'end_time_Tram', 'route_Tram']);
    expect(all.skip(fixes.length).any((s) => s.isFix), isFalse);
    expect([for (final s in all.skip(fixes.length)) s.id],
        ['breakfast', 'lunch', 'dinner']);
  });

  test('the first day asks where the trip starts', () {
    expect(suggest([], noStay: true, day: 0).first.id, 'start');
  });

  test('meals are known by tag, name or time', () {
    final ids = [
      for (final s in suggest([
        plan('Pastéis', '08:30', '09:00', meal: 'Breakfast'),
        plan('Almuerzo con Ben', '15:00', '16:00'),
        plan('Fado', '20:00', '22:00', category: ActivityCategory.dining),
      ]))
        s.id,
    ];
    expect(ids, isEmpty);
  });

  test('a place that the day does not have is offered once', () {
    final ids = [
      for (final s in suggest([
        plan('Palace', '09:00', '10:00', location: 'Pena, Sintra, Portugal'),
        plan('Garden', '10:00', '11:00', location: 'Quinta, Sintra, Portugal'),
        plan('Castle', '12:00', '13:00', location: 'Alfama, Lisbon, Portugal'),
      ]))
        if (s.step is AddDayPlace) s.id,
    ];
    expect(ids, ['place_Sintra']);
  });
}
