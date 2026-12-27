import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/logistics/group_logistics.dart';
import 'package:trippy/models/models.dart';

/// November 2027
DateTime at(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2027, 11, day, hour, minute);

Flight fly(String number, String from, String to, DateTime departs,
        DateTime arrives,
        {String? part, bool arrival = false, bool departure = false, String? ref = 'X'}) =>
    Flight(
      id: '$number-${departs.day}',
      tripId: 't',
      airline: 'QR',
      flightNumber: number,
      departureAirport: from,
      arrivalAirport: to,
      departureTime: departs,
      arrivalTime: arrives,
      journeyPart: part,
      isMainArrival: arrival,
      isMainDeparture: departure,
      bookingRef: ref,
    );

Stay sleep(String name, int from, int until, {StayType type = StayType.hotel}) =>
    Stay(
      id: '$name$from',
      tripId: 't',
      type: type,
      name: name,
      checkInDate: at(from),
      checkOutDate: at(until),
      confirmationCode: 'X',
    );

Activity act(String title, int day, String start,
        {String? end,
        String? from,
        String? to,
        String? part,
        String? direction,
        bool shared = false,
        ActivityCategory category = ActivityCategory.dining,
        BookingStatus status = BookingStatus.booked}) =>
    Activity(
      id: '$title$day',
      tripId: 't',
      date: at(day),
      startTime: start,
      endTime: end,
      title: title,
      category: category,
      bookingStatus: status,
      fromLocation: from,
      toLocation: to,
      journeyPart: part,
      transportDirection: direction,
      isVisibleToGroup: shared,
    );

Activity ride(String title, int day, String start,
        {String? end, String? from, String? to, String? part, String? direction}) =>
    act(title, day, start,
        end: end,
        from: from,
        to: to,
        part: part,
        direction: direction,
        category: ActivityCategory.transport);

PartyPlans party(String name,
        {int start = 6,
        int end = 16,
        List<Flight> flights = const [],
        List<Stay> stays = const [],
        List<Activity> activities = const [],
        List<String> notNeeded = const [],
        bool seesAll = true,
        bool failed = false}) =>
    PartyPlans(
      tripId: 't_${name.toLowerCase()}',
      name: name,
      start: at(start),
      end: at(end),
      flights: flights,
      stays: stays,
      activities: activities,
      journeyNotNeeded: notNeeded,
      seesAll: seesAll,
      hasFailed: failed,
    );

String parts(PartyPlans p) =>
    [for (final l in p.journey.legs) '${l.name}:${l.part.name}'].join(' ');

String gaps(PartyPlans p, {DateTime? today}) => [
      for (final g in gapsOf(p, today: today ?? at(1)))
        g.kind == GapKind.nights
            ? 'nights ${g.from!.day}-${g.until!.day}'
            : g.items.isEmpty
                ? g.kind.name
                : '${g.kind.name}(${g.text})',
    ].join(' ');

void main() {
  final toBangkok = fly('QR 832', 'DOH', 'BKK', at(6, 2), at(6, 12));
  final toSiemReap = fly('PG 903', 'BKK', 'SAI', at(10, 8), at(10, 9));
  final home = fly('QR 971', 'SGN', 'DOH', at(16, 20), at(17, 0));

  test('works without Flutter, for the MCP server', () {
    final seen = <String>{};
    void check(String path) {
      if (!seen.add(path)) return;
      for (final line in File(path).readAsLinesSync()) {
        final target =
            RegExp(r"^(?:import|export) '([^']+)'").firstMatch(line)?.group(1);
        if (target == null) continue;
        expect(target, isNot(startsWith('package:flutter')), reason: path);
        if (!target.contains(':')) {
          check(File(path).parent.uri.resolve(target).toFilePath());
        }
      }
    }

    check('lib/core/logistics/group_logistics.dart');
    expect(seen.length, greaterThan(8));
  });

  group('a journey', () {
    final main = party('Kim',
        flights: [toBangkok, toSiemReap, home],
        stays: [sleep('Riva', 6, 10), sleep('Viroth', 10, 13), sleep('Rex', 13, 16)]);

    test('there, between and back', () {
      expect(parts(main), 'QR 832:there PG 903:between QR 971:back');
      expect(gaps(main), '');
    });

    test('joining later in another country', () {
      final leo = party('Leo',
          start: 10,
          flights: [fly('SQ 1', 'SIN', 'SAI', at(10, 13), at(10, 14)), home],
          stays: [sleep('Viroth', 10, 13), sleep('Rex', 13, 16)]);
      final maya = party('Maya',
          flights: [toBangkok, toSiemReap, fly('VN 1', 'SGN', 'HAN', at(14, 8), at(14, 10))],
          stays: [sleep('Riva', 6, 10), sleep('Viroth', 10, 14)],
          end: 14);
      final all = [main, leo, maya];
      expect(parts(leo), 'SQ 1:there QR 971:back');
      final notes = journeyNotes(all);
      expect(notes['t_leo']!.joins, isNotNull);
      expect(notes['t_kim'], (joins: null, leavesEarly: false));
      expect(notes['t_maya'], (joins: null, leavesEarly: true));
      // The others' flight that day
      expect(travelOf(all, JourneyPart.between).map((e) => namesOf(e.parties)),
          ['Kim, Maya']);
    });

    test('connections are one way, over midnight too', () {
      final p = party('Kim', flights: [
        fly('QR 702', 'JFK', 'DOH', at(5, 21), at(6, 17)),
        fly('QR 832', 'DOH', 'BKK', at(7, 2), at(7, 12)),
      ], stays: [
        sleep('Riva', 7, 16)
      ]);
      expect(parts(p), 'QR 702:there QR 832:there');
      expect(gaps(p), 'wayBack');
    });

    test('two nights on the way need a choice, which takes the first along',
        () {
      List<Flight> flights(String? part) => [
            fly('QR 702', 'JFK', 'DOH', at(6, 1), at(6, 17)),
            fly('QR 832', 'DOH', 'BKK', at(8, 20), at(9, 6), part: part),
          ];
      final stays = [sleep('Souq', 6, 8), sleep('Riva', 9, 16)];
      expect(parts(party('Priya', flights: flights(null), stays: stays)),
          'QR 702:there QR 832:between');
      expect(parts(party('Priya', flights: flights('there'), stays: stays)),
          'QR 702:there QR 832:there');
    });

    test('marks of flights count, a choice wins over them', () {
      final stays = [sleep('Home', 5, 6), sleep('Riva', 6, 16)];
      Flight f(bool arrival, [String? part]) =>
          fly('QR 1', 'DOH', 'BKK', at(6, 2), at(6, 12), arrival: arrival, part: part);
      expect(parts(party('Kim', flights: [f(false)], stays: stays)),
          'QR 1:between');
      expect(parts(party('Kim', flights: [f(true)], stays: stays)),
          'QR 1:there');
      expect(parts(party('Kim', flights: [f(true, 'between')], stays: stays)),
          'QR 1:between');
    });

    test('the next stay is not booked yet: not the way home', () {
      final p = party('Kim',
          flights: [toBangkok, toSiemReap], stays: [sleep('Riva', 6, 10)]);
      expect(parts(p), 'QR 832:there PG 903:between');
      expect(gaps(p), 'wayBack nights 10-16');
    });

    test('home early, to where it started', () {
      final p = party('Kim', flights: [
        toBangkok,
        fly('QR 833', 'BKK', 'DOH', at(12, 9), at(12, 13))
      ], stays: [
        sleep('Riva', 6, 12)
      ]);
      expect(parts(p), 'QR 832:there QR 833:back');
      expect(gaps(p), '');
    });

    test('only a way home', () {
      expect(parts(party('Kim', flights: [home])), 'QR 971:back');
      expect(gaps(party('Kim', flights: [home], notNeeded: ['there'])),
          'nights 6-16');
    });

    test('trains, night trains and local rides', () {
      final p = party('Kim', start: 6, end: 10, stays: [
        sleep('Lisbon', 6, 8),
        sleep('Night train', 8, 9, type: StayType.nightTrain),
        sleep('Porto', 9, 10),
      ], activities: [
        ride('Metro', 6, '10:00', end: '10:30', from: 'Rossio', to: 'Belém'),
        ride('Transfer', 6, '14:00', end: '15:30', direction: 'from_airport'),
        ride('AP 131', 6, '08:00', end: '11:00', from: 'Madrid', to: 'Lisbon'),
        ride('Sud Express', 8, '21:00', end: '08:00', from: 'Lisbon', to: 'Porto'),
        ride('Train to Braga', 10, '09:00'),
      ]);
      expect(parts(p), 'AP 131:there Sud Express:between Train to Braga:back');
      expect(gaps(p), '');
      final night = nightsOf([p])[1];
      expect(night.onTheWay.single.item.name, 'Sud Express');
      expect(night.stays, isEmpty);
      // Rides are part of the day
      expect(daysOf([p]).values.expand((e) => e).map((e) => e.item.title),
          ['Metro', 'Transfer']);
    });

    test('names of towns and airports', () {
      final p = party('Kim', activities: [
        ride('A', 6, '08:00', from: 'Lisboa Santa Apolónia', to: 'LIS'),
        ride('B', 7, '08:00', from: 'Lisbon (LIS)', to: 'Porto Campanhã'),
      ]);
      expect(p.journey.legs.single.name, 'B');
      expect(p.journey.legs.single.toTown, 'Porto');
    });
  });

  group('what is missing', () {
    test('the most important first', () {
      final p = party('Maya', flights: [
        fly('QR 832', 'DOH', 'BKK', at(6, 2), at(6, 12), ref: ' ')
      ], stays: [
        sleep('Riva', 6, 11),
        sleep('Rex', 13, 16)
      ], activities: [
        act('Dinner', 7, '19:00', status: BookingStatus.planned)
      ]);
      expect(gaps(p),
          'wayBack nights 11-13 reference(QR 832) notBooked(Dinner)');
      expect(gapsOf(p, today: at(1))[1].text, 'Nov 11 – 13, 2027');
      final trips = [party('Zoe', flights: [toBangkok, home], stays: [sleep('Riva', 6, 16)]), p];
      expect(byUrgency(trips, {for (final t in trips) t.tripId: gapsOf(t, today: at(1))})
          .map((t) => t.name), ['Maya', 'Zoe']);
    });

    test('nothing if it is over, shared only, or not loaded', () {
      expect(gaps(party('Kim')), 'wayThere wayBack nights 6-16');
      expect(gaps(party('Kim'), today: at(17)), '');
      expect(gaps(party('Kim', seesAll: false)), '');
      expect(gaps(party('Kim', failed: true)), '');
      expect(withoutWay([party('Kim', seesAll: false)], JourneyPart.back), isEmpty);
    });

    test('during the trip only what is ahead', () {
      expect(gaps(party('Kim'), today: at(10)), 'wayBack nights 10-16');
    });
  });

  test('same flight, hotel and dinner once, with everybody\'s own item', () {
    PartyPlans p(String name, String number) => party(name, flights: [
          fly(number, 'DOH', 'BKK', at(6, 2), at(6, 12)),
        ], stays: [
          sleep(name == 'Priya' ? 'Alfama' : 'Riva ', 6, 8)
        ], activities: [
          act('Dinner', 7, '19:00')
        ]);
    final all = [p('Kim', 'QR 832'), p('Maya', '832'), p('Priya', 'QR 900')];
    expect(travelOf(all, JourneyPart.there).map((e) => namesOf(e.parties)),
        ['Kim, Maya', 'Priya']);
    final nights = nightsOf(all);
    expect(nights.first.stays.map((e) => '${e.item.name}: ${namesOf(e.parties)}'),
        ['Alfama: Priya', 'Riva : Kim, Maya']);
    expect((nights.first.from, nights.first.nights), (at(6), 2));
    expect(nights.last.without, hasLength(3));
    expect(daysOf(all)[at(7)]!.single.of, hasLength(3));
  });

  test('who has other plans', () {
    final leo = party('Leo',
        start: 9,
        flights: [
          fly('LH 1', 'FRA', 'BKK', at(9, 11), at(9, 14, 5)),
          fly('LH 2', 'BKK', 'FRA', at(15, 13), at(15, 20)),
        ],
        stays: [sleep('Riva', 9, 15)],
        activities: [act('Museum', 11, '10:00', end: '12:00'), act('Tea', 12, '10:00')]);
    String? at_(int day, String from, [String? to]) =>
        clashOf(leo, act('New', day, from, end: to));
    expect(at_(8, '19:00'), 'Not on the trip that day');
    expect(at_(9, '10:00', '12:00'), 'Arrives at 2:05 PM that day');
    expect(at_(9, '19:00', '21:00'), isNull);
    expect(at_(11, '11:00', '13:00'), 'Has Museum then');
    expect(at_(11, '12:00', '13:00'), isNull);
    expect(at_(12, '10:00'), 'Has Tea then');
    expect(at_(12, '11:00', '12:00'), isNull);
    expect(at_(15, '12:00', '14:00'), 'Leaves at 1:00 PM that day');
    expect(clashOf(leo, sleep('Other', 14, 16)), 'Has Riva then');
    expect(clashOf(leo, sleep('Other', 15, 16)), isNull);
    expect(clashOf(leo, fly('X 1', 'BKK', 'HKT', at(11, 11), at(11, 12))),
        'Has Museum then');
  });

  test('lists to send have no private plans, notes or codes', () {
    final kim = party('Kim', flights: [toBangkok], stays: [
      sleep('Riva', 6, 8)
    ], activities: [
      act('Dinner', 7, '19:00', end: '21:00', shared: true),
      act('Doctor', 7, '10:00')
    ]);
    final leo = party('Leo', activities: [act('Dinner', 7, '19:00', end: '21:00', shared: true)]);
    expect(arrivalsText('Mekong', [kim, leo]),
        'Mekong: arrivals\n\nSat, Nov 6, 12:00 PM, QR 832 from DOH to BKK\nKim');
    expect(roomsText('Mekong', [kim, leo]),
        'Mekong: rooms\n\nRiva\nSat, Nov 6 – Mon, Nov 8: Kim');
    expect(daysText('Mekong', [kim, leo]),
        'Mekong: day by day\n\nSun, Nov 7\n7:00 – 9:00 PM, Dinner (everybody)');
    expect(privatePlans([kim, leo]), 1);
  });

  test('50 trips are quick', () {
    final trips = [
      for (var i = 0; i < 50; i++)
        party('P$i', flights: [toBangkok, toSiemReap, home], stays: [
          sleep('Riva', 6, 10),
          sleep('Hotel ${i % 5}', 10, 16)
        ], activities: [
          for (var d = 6; d < 16; d++)
            for (var n = 0; n < 5; n++) act('Plan $n ${i % 7}', d, '1$n:00'),
        ]),
    ];
    final watch = Stopwatch()..start();
    for (final t in trips) {
      gapsOf(t, today: at(1));
    }
    nightsOf(trips);
    daysOf(trips);
    JourneyPart.values.map((p) => travelOf(trips, p)).toList();
    journeyNotes(trips);
    expect(watch.elapsedMilliseconds, lessThan(1000));
    printOnFailure('${watch.elapsedMilliseconds} ms');
  });
}
