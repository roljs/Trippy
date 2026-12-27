import '../../models/models.dart';
import '../utils/airport_timezone_helper.dart';
import '../utils/date_formatters.dart';
import '../utils/plan_text.dart';
import '../utils/world_cities.dart';

/// Everything a coordinator needs to look after all trips of a group. The app
/// and the MCP server use it, so nothing here may need Flutter.

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _plusDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// One trip of a group with its plans, shared ones included
class PartyPlans {
  final String tripId;
  final String name;
  final String colorHex;
  final DateTime? start;
  final DateTime? end;

  /// `there` or `back`, for whoever starts at the place or stays there
  final List<String> journeyNotNeeded;
  final List<Flight> flights;
  final List<Stay> stays;
  final List<Activity> activities;

  /// Private plans are here too. Without it, nothing can be called missing.
  final bool seesAll;
  final bool canEdit;
  final bool isLoading;
  final bool hasFailed;

  PartyPlans({
    required this.tripId,
    required this.name,
    this.colorHex = '',
    this.start,
    this.end,
    this.journeyNotNeeded = const [],
    this.flights = const [],
    this.stays = const [],
    this.activities = const [],
    this.seesAll = false,
    this.canEdit = false,
    this.isLoading = false,
    this.hasFailed = false,
  });

  bool get isKnown =>
      seesAll && !isLoading && !hasFailed && start != null && end != null;

  late final Journey journey = Journey._(this);

  /// Not the nights on a plane or train that are stored as stays
  late final List<Stay> beds = [
    for (final s in stays)
      if (s.type != StayType.overnightFlight &&
          s.type != StayType.nightTrain &&
          s.overnightFlight == null)
        s,
  ];

  List<Stay> bedsFor(DateTime night) => [
        for (final s in beds)
          if (!night.isBefore(dayOf(s.checkInDate)) &&
              night.isBefore(_plusDays(dayOf(s.checkInDate), s.nights)))
            s,
      ];
}

enum JourneyPart {
  there,
  between,
  back;

  static JourneyPart? of(String? value) =>
      values.where((p) => p.name == value).firstOrNull;
}

/// A flight, or a ride from one town to another
class Leg {
  final Object item;
  final DateTime departs;
  final DateTime arrives;
  final String from;
  final String to;
  JourneyPart part = JourneyPart.between;

  Leg._(this.item, this.departs, this.arrives, this.from, this.to);

  String get id =>
      item is Flight ? (item as Flight).id : (item as Activity).id;
  String get name => item is Flight
      ? flightName(item as Flight)
      : (item as Activity).title;

  /// What someone chose, rather than what the plans suggest
  JourneyPart? get chosen => switch (item) {
        final Flight f => JourneyPart.of(f.journeyPart) ??
            (f.isMainArrival
                ? JourneyPart.there
                : f.isMainDeparture
                    ? JourneyPart.back
                    : null),
        final Activity a => JourneyPart.of(a.journeyPart),
        _ => null,
      };

  String get fromTown => _townOf(from)?.name ?? from;
  String get toTown => _townOf(to)?.name ?? to;

  bool isOnRoad(DateTime night) =>
      !dayOf(departs).isAfter(night) && dayOf(arrives).isAfter(night);

  /// Null for a local ride, such as a transfer from the airport
  static Leg? of(Object item) {
    if (item is Flight) {
      return Leg._(item, item.departureTime, item.arrivalTime,
          item.departureAirport.trim(), item.arrivalAirport.trim());
    }
    if (item is! Activity || item.category != ActivityCategory.transport) {
      return null;
    }
    final from = item.effectiveFromLocation?.trim() ?? '';
    final to = item.effectiveToLocation?.trim() ?? '';
    final departs = item.startDateTime;
    final leg = Leg._(item, departs, activityEnd(item), from, to);
    if (JourneyPart.of(item.journeyPart) != null) return leg;
    if (item.isToAirport || item.isFromAirport || item.flightId != null) {
      return null;
    }
    final a = _townOf(from);
    final b = _townOf(to);
    if (a != null && b != null) return _isSameTown(a, b) ? null : leg;
    // Places nobody knows by name: a long ride, or one that sounds like it
    final title = item.title.toLowerCase();
    if (title.contains('airport')) return null;
    return leg.arrives.difference(departs).inMinutes >= 60 ||
            RegExp(r'\b(train|ferry|coach|night bus)\b').hasMatch(title)
        ? leg
        : null;
  }
}

/// The next day if it ends earlier than it starts
DateTime activityEnd(Activity item) {
  final start = item.startDateTime;
  final parts = (item.endTime ?? '').split(':');
  final hour = int.tryParse(parts.first);
  if (hour == null) return start;
  final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  final end = DateTime(start.year, start.month, start.day, hour, minute);
  return end.isBefore(start)
      ? DateTime(start.year, start.month, start.day + 1, hour, minute)
      : end;
}

bool _isSameTown(WorldCity a, WorldCity b) => a.lat == b.lat && a.lng == b.lng;

/// The town in [text], such as `JFK`, `Lisbon (LIS)` or `Porto Campanhã`
WorldCity? _townOf(String text) {
  if (text.isEmpty) return null;
  final words = text
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  for (final word in words) {
    if (word.length == 3 && word == word.toUpperCase()) {
      if (WorldCity.byAirport(word) case final city?) return city;
    }
  }
  if (WorldCity.named(text) case final city?) return city;
  final code = AirportTimezoneHelper.extractIataCode(text);
  return code == null ? null : WorldCity.byAirport(code);
}

/// How one party gets there, around and home. It follows from this trip alone,
/// never from the dates or places of the group.
class Journey {
  final List<Leg> legs;

  List<Leg> _of(JourneyPart part) => [
        for (final leg in legs)
          if (leg.part == part) leg,
      ];
  late final List<Leg> there = _of(JourneyPart.there);
  late final List<Leg> between = _of(JourneyPart.between);
  late final List<Leg> back = _of(JourneyPart.back);

  Journey._(PartyPlans party) : legs = _sorted(party);

  static List<Leg> _sorted(PartyPlans party) {
    final legs = [
      for (final Object item in [...party.flights, ...party.activities])
        ?Leg.of(item),
    ]..sort((a, b) => a.departs.compareTo(b.departs));
    if (legs.isEmpty) return legs;

    bool sleepsBetween(DateTime from, DateTime until) {
      for (var d = dayOf(from); d.isBefore(dayOf(until)); d = _plusDays(d, 1)) {
        if (party.bedsFor(d).isNotEmpty) return true;
      }
      return false;
    }

    // Connections are one way
    final chains = <List<Leg>>[];
    for (final leg in legs) {
      final last = chains.lastOrNull?.last;
      if (last != null &&
          leg.departs.difference(last.arrives).inHours < 24 &&
          !sleepsBetween(last.arrives, leg.departs)) {
        chains.last.add(leg);
      } else {
        chains.add([leg]);
      }
    }

    final starts = party.beds.map((s) => dayOf(s.checkInDate));
    final first = chains.first;
    final firstDay = dayOf(first.first.departs);
    final end = party.end == null ? null : dayOf(party.end!);
    final isOnlyLastDay = chains.length == 1 &&
        end != null &&
        party.start != null &&
        dayOf(party.start!).isBefore(end) &&
        !firstDay.isBefore(end);
    if (!starts.any((day) => day.isBefore(firstDay)) && !isOnlyLastDay) {
      for (final leg in first) {
        leg.part = JourneyPart.there;
      }
    }
    final last = chains.last;
    final lastDay = dayOf(last.last.arrives);
    final sleepsAfter = party.beds.any(
        (s) => _plusDays(dayOf(s.checkInDate), s.nights).isAfter(lastDay));
    // Days before the trip ends, and not back where it started: the next stay
    // is just not booked yet
    final home = _townOf(first.first.from);
    final arrival = _townOf(last.last.to);
    final isOnward = end != null &&
        daysBetween(lastDay, end) >= 2 &&
        (home == null || arrival == null || !_isSameTown(home, arrival));
    if (last.first.part != JourneyPart.there && !sleepsAfter && !isOnward) {
      for (final leg in last) {
        leg.part = JourneyPart.back;
      }
    }

    // A choice wins, and takes what comes before or after with it
    for (final (i, leg) in legs.indexed) {
      final chosen = leg.chosen;
      if (chosen == null) continue;
      leg.part = chosen;
      final along = switch (chosen) {
        JourneyPart.there => legs.take(i),
        JourneyPart.back => legs.skip(i + 1),
        JourneyPart.between => const <Leg>[],
      };
      for (final other in along) {
        if (other.chosen == null) other.part = chosen;
      }
    }
    return legs;
  }

  /// A way is there, or nobody needs one
  bool has(JourneyPart part) => legs.any((l) => l.part == part);
}

// --- What is missing ---

enum GapKind { wayThere, wayBack, nights, documents, reference, notBooked }

/// Something a trip still needs
class LogisticsGap {
  final GapKind kind;

  /// The plans it is about, if any
  final List<({String id, String name})> items;

  /// The first night and the morning after the last, for [GapKind.nights]
  final DateTime? from;
  final DateTime? until;

  const LogisticsGap(this.kind, {this.items = const [], this.from, this.until});

  int get nights => from == null ? 0 : daysBetween(from!, until!);

  String get title => switch (kind) {
        GapKind.wayThere => 'No way there yet',
        GapKind.wayBack => 'No way home yet',
        GapKind.nights => 'No stay for ${nightsText(nights)}',
        GapKind.documents => items.length == 1
            ? '1 travel document isn\'t ready'
            : '${items.length} travel documents aren\'t ready',
        GapKind.reference => 'No booking reference',
        GapKind.notBooked => items.length == 1
            ? '1 activity is only planned'
            : '${items.length} activities are only planned',
      };

  String get text => switch (kind) {
        GapKind.wayThere => 'No flight or other travel at the start',
        GapKind.wayBack => 'No flight or other travel at the end',
        GapKind.nights => DateFormatters.tripDates(from!, until!),
        GapKind.documents => items.map((i) => i.name).join('; '),
        _ => items.map((i) => i.name).join(', '),
      };
}

/// On the way or at home on that night
bool _isAway(PartyPlans party, DateTime night) {
  final journey = party.journey;
  final legs = journey.legs;
  // Waiting for a connection, rather than a night in a town
  bool waits(int i) =>
      legs[i].departs.difference(legs[i - 1].arrives).inHours < 12 &&
      !dayOf(legs[i - 1].arrives).isAfter(night) &&
      dayOf(legs[i].departs).isAfter(night);
  return legs.any((l) => l.isOnRoad(night)) ||
      [for (var i = 1; i < legs.length; i++) i].any(waits) ||
      (journey.there.isNotEmpty &&
          night.isBefore(dayOf(journey.there.first.departs))) ||
      (journey.back.isNotEmpty &&
          !night.isBefore(dayOf(journey.back.last.arrives)));
}

/// The nights of a trip that somebody has to sleep somewhere
({int booked, List<DateTime> missing}) nightsNeeded(PartyPlans party) {
  var booked = 0;
  final missing = <DateTime>[];
  if (party.start == null || party.end == null) {
    return (booked: 0, missing: missing);
  }
  final end = dayOf(party.end!);
  for (var d = dayOf(party.start!); d.isBefore(end); d = _plusDays(d, 1)) {
    if (party.bedsFor(d).isNotEmpty) {
      booked++;
    } else if (!_isAway(party, d)) {
      missing.add(d);
    }
  }
  return (booked: booked, missing: missing);
}

bool _blank(String? text) => text?.trim().isEmpty ?? true;

/// What [party] still needs, the most important first. Nothing for a trip that
/// is over or not completely known.
List<LogisticsGap> gapsOf(PartyPlans party,
    {required DateTime today, LogisticsGap? documents}) {
  final now = dayOf(today);
  if (!party.isKnown || dayOf(party.end!).isBefore(now)) return const [];
  final start = dayOf(party.start!);
  final journey = party.journey;
  bool needs(JourneyPart part) =>
      !journey.has(part) && !party.journeyNotNeeded.contains(part.name);
  final gaps = [
    if (!start.isBefore(now) && needs(JourneyPart.there))
      const LogisticsGap(GapKind.wayThere),
    if (needs(JourneyPart.back)) const LogisticsGap(GapKind.wayBack),
  ];

  DateTime? from, until;
  void close() {
    if (from != null) {
      gaps.add(LogisticsGap(GapKind.nights, from: from, until: until));
    }
  }

  for (final night in nightsNeeded(party).missing) {
    if (night.isBefore(now)) continue;
    if (night != until) {
      close();
      from = night;
    }
    until = _plusDays(night, 1);
  }
  close();

  if (documents != null) gaps.add(documents);

  // The reference of a shared plan may be in the details each party keeps
  final withoutReference = [
    for (final f in party.flights)
      if (!f.isGroupItem &&
          !dayOf(f.departureTime).isBefore(now) &&
          _blank(f.bookingRef) &&
          f.attachments.isEmpty)
        (id: f.id, name: flightName(f)),
    for (final s in party.beds)
      if (!s.isGroupItem &&
          !dayOf(s.checkInDate).isBefore(now) &&
          _blank(s.confirmationCode) &&
          s.attachments.isEmpty)
        (id: s.id, name: s.name),
  ];
  if (withoutReference.isNotEmpty) {
    gaps.add(LogisticsGap(GapKind.reference, items: withoutReference));
  }

  final notBooked = [
    for (final a in party.activities)
      if (a.bookingStatus == BookingStatus.planned &&
          a.category != ActivityCategory.stay &&
          a.category != ActivityCategory.custom &&
          (a.category != ActivityCategory.transport || Leg.of(a) != null) &&
          !a.isCompleted &&
          !dayOf(a.date).isBefore(now))
        (id: a.id, name: a.title),
  ];
  if (notBooked.isNotEmpty) {
    gaps.add(LogisticsGap(GapKind.notBooked, items: notBooked));
  }
  return gaps;
}

/// Trips that need the most come first
List<PartyPlans> byUrgency(
    List<PartyPlans> parties, Map<String, List<LogisticsGap>> gaps) {
  int rank(PartyPlans p) =>
      gaps[p.tripId]?.firstOrNull?.kind.index ?? GapKind.values.length;
  int count(PartyPlans p) => gaps[p.tripId]?.length ?? 0;
  return [
    for (final (i, p) in parties.indexed) (i, p),
  ]
      .sortedBy((a, b) {
        final byRank = rank(a.$2) - rank(b.$2);
        if (byRank != 0) return byRank;
        final byCount = count(b.$2) - count(a.$2);
        return byCount != 0 ? byCount : a.$1 - b.$1;
      })
      .map((e) => e.$2)
      .toList();
}

extension<T> on List<T> {
  List<T> sortedBy(int Function(T, T) compare) => [...this]..sort(compare);
}

// --- Who joins later or leaves early ---

typedef JourneyNotes = ({String? joins, bool leavesEarly});

/// Compares the trips of a group, for a remark only
Map<String, JourneyNotes> journeyNotes(List<PartyPlans> parties) {
  final arrivals = {
    for (final p in parties)
      if (p.journey.there.isNotEmpty) p.tripId: p.journey.there.last,
  };
  final departures = {
    for (final p in parties)
      if (p.journey.back.isNotEmpty) p.tripId: p.journey.back.first,
  };
  // The most common one. If there is none, the one that comes first.
  T? common<T>(Iterable<T> values) {
    final counts = <T, int>{};
    for (final v in values) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    T? best;
    for (final e in counts.entries) {
      if (best == null || e.value > counts[best]!) best = e.key;
    }
    return best;
  }

  final inOrder = arrivals.values.toList()
      .sortedBy((a, b) => a.arrives.compareTo(b.arrives));
  final town = common(inOrder.map((l) => l.toTown));
  final day = common(inOrder.map((l) => dayOf(l.arrives)));
  final lastDay = common(departures.values
      .toList()
      .sortedBy((a, b) => b.departs.compareTo(a.departs))
      .map((l) => dayOf(l.departs)));
  return {
    for (final p in parties)
      p.tripId: (
        joins: switch (arrivals[p.tripId]) {
          final leg?
              when arrivals.length > 1 &&
                  (leg.toTown != town ||
                      daysBetween(day!, leg.arrives) >= 2) =>
            leg.toTown,
          _ => null,
        },
        leavesEarly: switch (departures[p.tripId]) {
          final leg? when departures.length > 1 =>
            daysBetween(leg.departs, lastDay!) >= 2,
          _ => false,
        },
      ),
  };
}

// --- The same plan once ---

/// A plan with every party that has it, each with its own item
class PlanEntry<T extends Object> {
  final List<({PartyPlans party, T item})> of;
  const PlanEntry(this.of);

  T get item => of.first.item;
  List<PartyPlans> get parties => [for (final e in of) e.party];
}

List<PlanEntry<T>> _merge<T extends Object>(
  Iterable<(PartyPlans, T)> plans,
  Object Function(T) keyOf,
  int Function(T, T) order,
) {
  final merged = <Object, PlanEntry<T>>{};
  for (final (party, item) in plans) {
    final entry = merged.putIfAbsent(keyOf(item), () => PlanEntry<T>([]));
    if (!entry.of.any((e) => e.party == party)) {
      entry.of.add((party: party, item: item));
    }
  }
  return merged.values.toList()..sort((a, b) => order(a.item, b.item));
}

Object _keyOfActivity(Activity a) =>
    (a.title.trim().toLowerCase(), dayOf(a.date), a.startTime);

Object _keyOfLeg(Leg leg) {
  if (leg.item is Activity) return _keyOfActivity(leg.item as Activity);
  final number =
      (leg.item as Flight).flightNumber.replaceAll(RegExp(r'\D'), '');
  return (
    number.isEmpty ? leg.id : number,
    leg.from.toUpperCase(),
    leg.departs,
  );
}

/// All travel between towns by [part], arrivals in the order they arrive
List<PlanEntry<Leg>> travelOf(List<PartyPlans> parties, JourneyPart part) =>
    _merge<Leg>(
      [
        for (final p in parties)
          for (final leg in p.journey.legs)
            if (leg.part == part) (p, leg),
      ],
      _keyOfLeg,
      part == JourneyPart.there
          ? (a, b) => a.arrives.compareTo(b.arrives)
          : (a, b) => a.departs.compareTo(b.departs),
    );

/// Whose way there or home is missing
List<PartyPlans> withoutWay(List<PartyPlans> parties, JourneyPart part) => [
      for (final p in parties)
        if (p.isKnown &&
            !p.journey.has(part) &&
            !p.journeyNotNeeded.contains(part.name))
          p,
    ];

/// Where everybody sleeps, for one or more nights in a row that are the same
class NightsBlock {
  final DateTime from;

  /// The morning after the last night
  final DateTime until;
  final List<PlanEntry<Stay>> stays;
  final List<PlanEntry<Leg>> onTheWay;
  final List<PartyPlans> without;

  const NightsBlock(
      this.from, this.until, this.stays, this.onTheWay, this.without);

  int get nights => daysBetween(from, until);
}

String _keyOfStay(Stay s) => s.name.trim().toLowerCase();

List<NightsBlock> nightsOf(List<PartyPlans> parties) {
  final missing = {
    for (final p in parties)
      if (p.isKnown) p: nightsNeeded(p).missing.toSet(),
  };
  final days = <DateTime>{
    for (final p in parties) ...[
      for (final s in p.beds)
        for (var n = 0; n < s.nights; n++) _plusDays(dayOf(s.checkInDate), n),
      for (final leg in p.journey.legs)
        for (var n = 0; n < daysBetween(leg.departs, leg.arrives); n++)
          _plusDays(dayOf(leg.departs), n),
    ],
    for (final nights in missing.values) ...nights,
  }.toList()
    ..sort();

  final blocks = <NightsBlock>[];
  String? previous;
  for (final day in days) {
    final stays = _merge<Stay>(
        [
          for (final p in parties)
            for (final s in p.bedsFor(day)) (p, s),
        ],
        _keyOfStay,
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final onTheWay = _merge<Leg>(
        [
          for (final p in parties)
            if (p.bedsFor(day).isEmpty)
              for (final leg in p.journey.legs)
                if (leg.isOnRoad(day)) (p, leg),
        ],
        _keyOfLeg,
        (a, b) => a.departs.compareTo(b.departs));
    final without = [
      for (final e in missing.entries)
        if (e.value.contains(day)) e.key,
    ];
    String who(Iterable<PartyPlans> parties) =>
        parties.map((p) => p.tripId).join(',');
    final signature = [
      for (final e in stays) '${_keyOfStay(e.item)}:${who(e.parties)}',
      for (final e in onTheWay) '${e.item.id}:${who(e.parties)}',
      who(without),
    ].join('|');
    final next = _plusDays(day, 1);
    if (signature == previous && blocks.last.until == day) {
      final b = blocks.removeLast();
      blocks.add(NightsBlock(b.from, next, b.stays, b.onTheWay, b.without));
    } else {
      blocks.add(NightsBlock(day, next, stays, onTheWay, without));
    }
    previous = signature;
  }
  return blocks;
}

/// What happens on each day, without the travel between towns
Map<DateTime, List<PlanEntry<Activity>>> daysOf(List<PartyPlans> parties) {
  final days = <DateTime, List<PlanEntry<Activity>>>{};
  final plans = _merge<Activity>(
    [
      for (final p in parties)
        for (final a in p.activities)
          if (a.category != ActivityCategory.stay && Leg.of(a) == null) (p, a),
    ],
    _keyOfActivity,
    (a, b) => a.startDateTime.compareTo(b.startDateTime),
  );
  for (final plan in plans) {
    days.putIfAbsent(dayOf(plan.item.date), () => []).add(plan);
  }
  return days;
}

// --- Adding a plan ---

/// What [party] has at the time of [item], a new flight, stay or activity.
/// Null if nothing is in the way.
String? clashOf(PartyPlans party, Object item) {
  String time(DateTime d) => DateFormatters.time12.format(d);
  if (item is Stay) {
    final from = dayOf(item.checkInDate);
    for (var n = 0; n < item.nights; n++) {
      final other = party
          .bedsFor(_plusDays(from, n))
          .where((s) => s.id != item.id)
          .firstOrNull;
      if (other != null) return 'Has ${other.name} then';
    }
    return null;
  }
  final (id, start, end) = switch (item) {
    final Flight f => (f.id, f.departureTime, f.arrivalTime),
    final Activity a => (a.id, a.startDateTime, activityEnd(a)),
    _ => throw ArgumentError.value(item),
  };
  bool overlaps(DateTime from, DateTime until) => start == end || from == until
      ? !from.isAfter(start) && until.isAfter(start) ||
          !start.isAfter(from) && end.isAfter(from) ||
          start == from
      : from.isBefore(end) && until.isAfter(start);
  final day = dayOf(start);
  if (item is Activity) {
    if (party.start != null && day.isBefore(dayOf(party.start!)) ||
        party.end != null && day.isAfter(dayOf(party.end!))) {
      return 'Not on the trip that day';
    }
    final arrives = party.journey.there.lastOrNull?.arrives;
    if (arrives != null && arrives.isAfter(start)) {
      return dayOf(arrives) == day
          ? 'Arrives at ${time(arrives)} that day'
          : 'Arrives ${DateFormatters.dayHeader.format(arrives)}';
    }
    final leaves = party.journey.back.firstOrNull?.departs;
    if (leaves != null && leaves.isBefore(end)) {
      return dayOf(leaves) == day
          ? 'Leaves at ${time(leaves)} that day'
          : 'Leaves ${DateFormatters.dayHeader.format(leaves)}';
    }
  }
  for (final leg in party.journey.legs) {
    if (leg.id != id && overlaps(leg.departs, leg.arrives)) {
      return 'Has ${leg.name} then';
    }
  }
  for (final a in party.activities) {
    if (a.id != id && overlaps(a.startDateTime, activityEnd(a))) {
      return 'Has ${a.title} then';
    }
  }
  return null;
}

// --- Lists as text ---

String namesOf(Iterable<PartyPlans> parties) =>
    parties.map((p) => p.name).join(', ');

/// When and where everybody arrives, for a driver. No notes or codes.
String arrivalsText(String title, List<PartyPlans> parties) => _list([
      '$title: arrivals',
      for (final entry in _merge<Leg>(
          [
            for (final p in parties)
              if (p.journey.there.isNotEmpty) (p, p.journey.there.last),
          ],
          _keyOfLeg,
          (a, b) => a.arrives.compareTo(b.arrives)))
        '${_when(entry.item.arrives)}, ${entry.item.name}'
            '${entry.item.from.isEmpty ? '' : ' from ${entry.item.from}'}'
            '${entry.item.to.isEmpty ? '' : ' to ${entry.item.to}'}\n'
            '${namesOf(entry.parties)}',
    ]);

/// Who stays where and when, for a hotel
String roomsText(String title, List<PartyPlans> parties) {
  final stays = _merge<Stay>(
      [
        for (final p in parties)
          for (final s in p.beds) (p, s),
      ],
      _keyOfStay,
      (a, b) => a.checkInDate.compareTo(b.checkInDate));
  return _list([
    '$title: rooms',
    for (final stay in stays)
      [
        stay.item.name,
        if (!_blank(stay.item.address)) stay.item.address!.trim(),
        for (final p in parties)
          for (final s in p.beds)
            if (_keyOfStay(s) == _keyOfStay(stay.item))
              '${DateFormatters.dayHeader.format(s.checkInDate)} – '
                  '${DateFormatters.dayHeader.format(s.checkOutDate)}: '
                  '${p.name}',
      ].join('\n'),
  ]);
}

/// What happens each day. Leaves out what is private to one trip.
String daysText(String title, List<PartyPlans> parties) {
  final days = daysOf([for (final p in parties) _shared(p)]);
  return _list([
    '$title: day by day',
    for (final MapEntry(key: day, value: plans) in days.entries)
      [
        DateFormatters.dayHeader.format(day),
        for (final plan in plans)
          '${activityTime(plan.item)}, ${plan.item.title} '
              '(${plan.of.length == parties.length && parties.length > 1 ? 'everybody' : namesOf(plan.parties)})',
      ].join('\n'),
  ]);
}

/// How many plans [daysText] leaves out
int privatePlans(List<PartyPlans> parties) {
  int count(List<PartyPlans> of) => daysOf(of)
      .values
      .expand((plans) => plans)
      .fold(0, (sum, plan) => sum + plan.of.length);
  return count(parties) - count([for (final p in parties) _shared(p)]);
}

PartyPlans _shared(PartyPlans p) =>
    PartyPlans(tripId: p.tripId, name: p.name, activities: [
      for (final a in p.activities)
        if (a.isGroupItem || a.isVisibleToGroup) a,
    ]);

String _when(DateTime time) => '${DateFormatters.dayHeader.format(time)}, '
    '${DateFormatters.time12.format(time)}';

String _list(List<String> blocks) => blocks.join('\n\n');

/// [item] as a plan of its own in another trip. Documents and what it was
/// linked to stay behind. So does what is [personal] to whoever had it: notes,
/// codes and seat.
T copyFor<T extends Object>(T item, String tripId, String id,
    {bool personal = false}) {
  const linked = [
    'attachments', 'attachmentMeta', 'linkedActivityIds', //
    'stayId', 'flightId', 'fromStayId', 'toStayId', 'transportDirection',
    'groupId', 'ownerTripId', 'ownerPartyName', 'ownedByCoordinators',
    'participantTripIds', 'excludedTripIds', 'promotedAt',
    'journeyPart', 'isMainArrival', 'isMainDeparture',
    'isCompleted', 'lastModifiedAt', 'lastModifiedSource',
  ];
  const own = [
    'notes', 'bookingRef', 'confirmationCode', 'confirmationRef', //
    'ticketUrl', 'links', 'seat', 'cost', 'overnightFlight',
  ];
  Map<String, dynamic> stripped(Map<String, dynamic> map) => {
        for (final e in map.entries)
          if (!linked.contains(e.key) && !(personal && own.contains(e.key)))
            e.key: e.value,
        'id': id,
        'tripId': tripId,
      };
  return switch (item) {
    final Flight f => Flight.fromMap(stripped(f.toMap())),
    final Stay s => Stay.fromMap(stripped(s.toMap())),
    final Activity a => Activity.fromMap(stripped(a.toMap())),
    _ => throw ArgumentError.value(item),
  } as T;
}
