import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/logistics/trip_countries.dart';
import 'package:trippy/core/utils/countries.dart';
import 'package:trippy/core/utils/world_cities.dart';
import 'package:trippy/models/models.dart';

DateTime day(int d, [int h = 0, int m = 0]) => DateTime(2027, 11, d, h, m);

Trip trip({
  int from = 6,
  int to = 12,
  String destination = 'Southeast Asia',
  Map<int, List<String>> places = const {},
  Map<int, List<String>> countries = const {},
}) =>
    Trip(
      id: 't',
      title: 'Mekong',
      destination: destination,
      startDate: day(from),
      endDate: day(to),
      ownerId: 'u',
      inviteCode: 'CODE-1',
      members: const {},
      dayLocations: {
        for (final e in places.entries) Trip.dateToKey(day(e.key)): e.value,
      },
      dayCountries: {
        for (final e in countries.entries) Trip.dateToKey(day(e.key)): e.value,
      },
      createdAt: day(1),
      updatedAt: day(1),
    );

Stay stay(int from, int to, String address, {String name = 'Hotel'}) => Stay(
      id: '$from',
      tripId: 't',
      name: name,
      type: StayType.hotel,
      address: address,
      checkInDate: day(from, 15),
      checkOutDate: day(to, 11),
    );

Flight flight(String from, DateTime departs, String to, DateTime arrives) =>
    Flight(
      id: '$from$to',
      tripId: 't',
      airline: 'QR',
      flightNumber: 'QR 1',
      departureAirport: from,
      arrivalAirport: to,
      departureTime: departs,
      arrivalTime: arrives,
    );

List<String?> mains(List<DayCountries> days) => [for (final d in days) d.main];

void main() {
  group('Countries', () {
    test('has every country once, and knows those of all towns', () {
      expect(Country.all, hasLength(250));
      expect({for (final c in Country.all) c.code}, hasLength(250));
      expect(Country.byCode('xk')?.name, 'Kosovo');
      for (final city in WorldCity.all) {
        expect(Country.byCode(city.country), isNotNull, reason: city.name);
      }
      // No name leads to two countries
      final names = <String, String>{};
      for (final c in Country.all) {
        for (final name in {c.name, ...c.aliases}.map(plainText).toSet()) {
          expect(names.putIfAbsent(name, () => c.code), c.code, reason: name);
        }
      }
    });

    test('are found by the start of a word, other names and codes', () {
      List<String> names(String query) =>
          [for (final c in Country.search(query)) c.name];
      expect(names('vi').first, 'Vietnam');
      expect(names('vi'),
          containsAll(['Bolivia', 'Saint Vincent and the Grenadines']));
      expect(names('viet nam'), ['Vietnam']);
      expect(names('camboya'), ['Cambodia']);
      expect(names('UK').first, 'United Kingdom');
      expect(names('cote'), ["Côte d'Ivoire"]);
      expect(names('atlantis'), isEmpty);
      expect(Country.similarTo('Veitnam').first.name, 'Vietnam');
      expect(Country.similarTo('Atlantis'), isEmpty);
    });

    test('are read from addresses, airports and towns', () {
      const texts = {
        '12 Hang Be, Hoan Kiem, Hanoi, Vietnam': 'VN',
        'Siem Reap': 'KH',
        'Bangkok (BKK)': 'TH',
        'SFO': 'US',
        'Seattle, WA 98101': 'US',
        'Paris, TX': 'US',
        'Berlin, DE': 'DE',
        'Atlanta, Georgia': 'US',
        'Tbilisi, Georgia': 'GE',
        'Santa Fe, New Mexico': 'US',
        'Newark, New Jersey': 'US',
        'Port Moresby, Papua New Guinea': 'PG',
        'San José (SJO)': 'CR',
        'Liberia (LIR)': 'CR',
        'Via San Marco, Roma, Italia': 'IT',
        'Toronto, ON, Canada': 'CA',
        '10000 Hà Nội Vietnam': 'VN',
        'Michael Jordan Hotel': null,
        'Border crossing': null,
        '': null,
      };
      for (final MapEntry(:key, :value) in texts.entries) {
        expect(Country.inText(key)?.code, value, reason: key);
      }
    });
  });

  group('The country of a day', () {
    test('follows from the stay, the night on a plane and the last day', () {
      final days = countriesByDay(
        trip(from: 5, to: 13),
        stays: [
          stay(7, 10, 'Sukhumvit, Bangkok, Thailand'),
          stay(10, 12, 'Siem Reap, Cambodia'),
        ],
        flights: [
          flight('San Francisco (SFO)', day(5, 22), 'Doha (DOH)', day(6, 20)),
          flight('Doha (DOH)', day(6, 23), 'Bangkok (BKK)', day(7, 9)),
          flight('Siem Reap (SAI)', day(12, 20), 'Seoul (ICN)', day(13, 4)),
        ],
      );
      expect(mains(days),
          ['US', 'QA', 'TH', 'TH', 'TH', 'KH', 'KH', 'KH', 'KH']);
      expect(days.any((d) => d.isChosen), isFalse);
    });

    test('is not where the traveler only changes planes', () {
      final days = countriesByDay(
        trip(to: 8),
        flights: [
          flight('London (LHR)', day(6, 7), 'Doha (DOH)', day(6, 16)),
          flight('Doha (DOH)', day(6, 19), 'Muscat (MCT)', day(6, 21)),
        ],
      );
      expect(mains(days), ['OM', 'OM', 'OM']);
      expect(visitsOf(days).map((v) => v.code), isNot(contains('QA')));
    });

    test('falls back to places, the last arrival and the destination', () {
      expect(
          mains(countriesByDay(trip(to: 8, places: {
            6: ['Vietnam'],
            7: ['Siem Reap'],
            8: ['Border crossing'],
          }))),
          ['VN', 'KH', 'KH']);
      expect(
          mains(countriesByDay(trip(to: 8, destination: 'Lisbon, Portugal'))),
          ['PT', 'PT', 'PT']);
      expect(mains(countriesByDay(trip(to: 7))), [null, null]);
    });

    test('is the one somebody chose, whatever the plans say', () {
      final days = countriesByDay(
        trip(to: 7, places: {
          6: ['Thailand', 'Poipet'],
        }, countries: {
          6: ['KH'],
        }),
        stays: [stay(6, 7, 'Bangkok, Thailand')],
      );
      expect(days.first.codes, ['KH', 'TH']);
      expect(days.first.places, ['Poipet']);
      expect(days.first.names, ['Cambodia', 'Thailand', 'Poipet']);
      expect(days.first.isChosen, isTrue);
      expect(days.last.isChosen, isFalse);
    });
  });

  test('A country is listed once with all its periods', () {
    final visits = visitsOf(countriesByDay(trip(to: 10, countries: {
      6: ['TH'],
      7: ['TH', 'LA'],
      8: ['LA'],
      9: ['TH'],
      10: ['TH'],
    })));
    expect(visits.map((v) => v.name), ['Thailand', 'Laos']);
    expect(visits.first.periods, [
      (from: day(6), until: day(7)),
      (from: day(9), until: day(10)),
    ]);
    expect(visits.first.lastDay, day(10));
    expect(visits.first.days, 4);
    expect(visits.first.datesText(now: day(1)), 'Nov 6 – 7, Nov 9 – 10');
  });

  test('The next days change until the old country ends', () {
    final days = countriesByDay(trip(to: 11, countries: {
      6: ['TH'],
      7: ['TH'],
      8: ['TH', 'VN'],
      9: ['KH'],
      10: ['TH'],
      11: ['TH'],
    }));
    expect(countriesToSave(days, date: day(7), main: 'VN', nextDays: true), {
      day(7): ['VN'],
      day(8): ['VN'],
    });
    expect(
        countriesToSave(days, date: day(7), main: 'VN', others: ['TH']), {
      day(7): ['VN', 'TH'],
    });
  });

  test('A trip keeps its countries in JSON, and old files still open', () {
    final map = trip(countries: {
      6: ['KH', 'TH'],
    }).toMap();
    expect(Trip.fromMap(map).countriesOn(day(6)), ['KH', 'TH']);
    map['dayCountries'] = {
      '2027-11-06': ['kh', 'Nowhere', 'KH'],
      '2027-11-07': 'TH',
    };
    expect(Trip.fromMap(map).dayCountries, {
      '2027-11-06': ['KH'],
    });
    map.remove('dayCountries');
    expect(Trip.fromMap(map).dayCountries, isEmpty);
  });
}
