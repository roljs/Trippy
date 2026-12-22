import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/date_formatters.dart';
import 'package:trippy/core/utils/new_day_place.dart';
import 'package:trippy/core/utils/trip_scene.dart';
import 'package:trippy/core/utils/world_cities.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/common/trip_switcher.dart';

void main() {
  test('dates of a trip leave out what repeats', () {
    final now = DateTime(2026, 12, 21);
    String dates(DateTime a, DateTime b) =>
        DateFormatters.tripDates(a, b, now: now);
    expect(dates(DateTime(2026, 12, 20), DateTime(2026, 12, 26)),
        'Dec 20 – 26');
    expect(dates(DateTime(2026, 11, 28), DateTime(2026, 12, 2)),
        'Nov 28 – Dec 2');
    expect(dates(DateTime(2027, 5, 2), DateTime(2027, 5, 2)), 'May 2, 2027');
    expect(dates(DateTime(2026, 12, 30), DateTime(2027, 1, 2)),
        'Dec 30, 2026 – Jan 2, 2027');
  });

  test('times name the half of the day once if they can', () {
    expect(DateFormatters.timeRange('09:30', '10:15'), '9:30 – 10:15 AM');
    expect(DateFormatters.timeRange('11:30', '13:00'), '11:30 AM – 1:00 PM');
    expect(DateFormatters.timeRange('15:00', null), '3:00 PM');
    expect(DateFormatters.timeRange('15:00', ' '), '3:00 PM');
  });

  test('how long ago something was', () {
    final now = DateTime(2026, 12, 21, 9);
    String ago(DateTime time) => DateFormatters.ago(time, now: now);
    expect(ago(now), 'just now');
    expect(ago(DateTime(2026, 12, 21, 9, 5)), 'just now');
    expect(ago(DateTime(2026, 12, 21, 8, 59)), '1 minute ago');
    expect(ago(DateTime(2026, 12, 21, 8, 1)), '59 minutes ago');
    expect(ago(DateTime(2026, 12, 21, 1)), '8 hours ago');
    expect(ago(DateTime(2026, 12, 20, 23, 30)), 'yesterday');
    expect(ago(DateTime(2026, 12, 16)), '5 days ago');
    expect(ago(DateTime(2026, 12, 1)), 'Dec 1');
    expect(ago(DateTime(2025, 12, 21)), 'Dec 21, 2025');
  });

  Trip trip(String id, DateTime start, DateTime end,
          {String destination = 'Portugal',
          Map<String, List<String>> places = const {}}) =>
      Trip(
          id: id,
          title: id,
          destination: destination,
          startDate: start,
          endDate: end,
          dayLocations: places,
          ownerId: 'ann',
          inviteCode: id,
          members: const {'ann': MemberRole.owner},
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026));

  test('a trip is current from its first midnight to its last', () {
    final trips = [
      trip('old', DateTime(2025, 1, 1), DateTime(2025, 1, 5)),
      trip('now', DateTime(2026, 12, 20), DateTime(2026, 12, 26)),
      trip('later', DateTime(2027, 8, 1), DateTime(2027, 8, 9)),
      trip('recent', DateTime(2026, 6, 1), DateTime(2026, 6, 5)),
      trip('soon', DateTime(2027, 2, 1), DateTime(2027, 2, 9)),
    ];
    List<String> ids(List<Trip> list) => [for (final t in list) t.id];
    final all = tripsByTime(trips, DateTime(2026, 12, 21));
    expect(ids(all.current), ['now']);
    expect(ids(all.upcoming), ['soon', 'later']);
    expect(ids(all.past), ['recent', 'old']);

    final one = [trips[1]];
    expect(tripsByTime(one, DateTime(2026, 12, 19, 23, 59)).upcoming,
        hasLength(1));
    expect(tripsByTime(one, DateTime(2026, 12, 20)).current, hasLength(1));
    expect(tripsByTime(one, DateTime(2026, 12, 26, 23, 59)).current,
        hasLength(1));
    expect(tripsByTime(one, DateTime(2026, 12, 27)).past, hasLength(1));
  });

  test('a destination has the drawing of its first known place', () {
    for (final (destination, scene) in [
      ('Lisbon', TripScene.oldtown),
      ('LISBOA, Portugal', TripScene.oldtown),
      ('São Paulo', TripScene.skyline),
      ('Cancún', TripScene.coast),
      ('Tromsø & Oslo', TripScene.mountains),
      ('Egypt', TripScene.desert),
      ('Tokyo, then Bali', TripScene.skyline),
      ('Bali, then Tokyo', TripScene.coast),
      ('', TripScene.road),
      ('Somewhere new', TripScene.road),
      // Part of a longer word is not the place
      ('Bathtub Museum', TripScene.road),
    ]) {
      expect(TripScene.forDestination(destination), scene,
          reason: destination);
    }
  });

  group('Cities of the world', () {
    test('are found by each name and by airport', () {
      expect(WorldCity.byName(' lisboa ')?.airports, ['LIS']);
      expect(WorldCity.byName('São Paulo')?.lat,
          WorldCity.byName('Sao Paulo')?.lat);
      expect(WorldCity.byAirport('ORY')?.name, 'Paris');
      expect(WorldCity.byName('Nowhere'), isNull);
      expect(WorldCity.byAirport('ZZZ'), isNull);
    });

    test('are written down correctly', () {
      expect(WorldCity.all.length, greaterThan(300));
      for (final city in WorldCity.all) {
        expect(city.name.trim(), city.name);
        expect(city.name, isNotEmpty);
        expect(city.lat.abs(), lessThanOrEqualTo(90), reason: city.name);
        expect(city.lng.abs(), lessThanOrEqualTo(180), reason: city.name);
        for (final code in city.airports) {
          expect(code, matches(r'^[A-Z]{3}$'), reason: city.name);
        }
      }
    });
  });

  test('only a city that a day does not have yet is offered for it', () {
    final date = DateTime(2027, 5, 3);
    ({String city, List<String> dayLocations})? offer(String place,
            {List<String> has = const ['Lisbon']}) =>
        newPlaceForDay(
          trip: trip('t', DateTime(2027, 5, 2), DateTime(2027, 5, 8),
              places: {Trip.dateToKey(date): has}),
          date: date,
          place: place,
          stays: const [],
          flights: const [],
        );
    final sintra = offer('Pena Palace, Sintra, Portugal');
    expect(sintra?.city, 'Sintra');
    expect(sintra?.dayLocations, ['Lisbon', 'Sintra']);
    expect(offer('Castle, Lisbon, Portugal'), isNull);
    expect(offer('Pena Palace, Sintra, Portugal', has: ['Sintra']), isNull);
    expect(offer(''), isNull);
  });
}
