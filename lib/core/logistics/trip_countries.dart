import '../../models/models.dart';
import '../utils/countries.dart';
import '../utils/date_formatters.dart';
import 'group_logistics.dart';

/// Which countries a trip visits and when. The app and the MCP server use it,
/// so nothing here may need Flutter.

/// The countries and other places of one day
class DayCountries {
  final DateTime date;

  /// Codes, the main country first. Empty if nothing says where the day is.
  final List<String> codes;

  /// Free names, without those that are countries
  final List<String> places;

  /// Somebody chose the main country, rather than Trippy
  final bool isChosen;

  const DayCountries(this.date, this.codes, this.places,
      {required this.isChosen});

  String? get main => codes.firstOrNull;
  List<String> get others => codes.skip(1).toList();

  /// What to show for the day: its main country, then the others and places
  List<String> get names => [for (final c in codes) Country.nameOf(c), ...places];
}

/// A country with the days that a trip is there
class CountryVisit {
  final String code;
  final List<({DateTime from, DateTime until})> periods;
  const CountryVisit(this.code, this.periods);

  String get name => Country.nameOf(code);
  DateTime get firstDay => periods.first.from;
  DateTime get lastDay => periods.last.until;
  int get days =>
      periods.fold(0, (sum, p) => sum + daysBetween(p.from, p.until) + 1);

  /// Such as "Nov 6 – 9, Nov 15 – 16"
  String datesText({DateTime? now}) => [
        for (final p in periods)
          DateFormatters.tripDates(p.from, p.until, now: now),
      ].join(', ');
}

/// The countries of every day of [trip]. Where nobody chose the main country,
/// it follows from the plans, which include those shared by the group.
List<DayCountries> countriesByDay(
  Trip trip, {
  List<Stay> stays = const [],
  List<Flight> flights = const [],
  List<Activity> activities = const [],
}) {
  final plans = PartyPlans(
    tripId: trip.id,
    name: '',
    start: trip.startDate,
    end: trip.endDate,
    stays: stays,
    flights: flights,
    activities: activities,
  );
  final legs = plans.journey.legs;
  final destination = Country.inText(trip.destination)?.code;
  final days = <DayCountries>[];

  String? workOut(DateTime day, List<String> named, List<String> places) {
    for (final bed in plans.bedsFor(day)) {
      final country = Country.inText(bed.address) ?? Country.inText(bed.name);
      if (country != null) return country.code;
    }
    for (final leg in legs) {
      if (!leg.isOnRoad(day)) continue;
      if (Country.inText(leg.from) case final country?) return country.code;
    }
    if (days.isNotEmpty && isSameDate(day, trip.endDate)) {
      if (days.last.main case final country?) return country;
    }
    if (named.isNotEmpty) return named.first;
    for (final place in places) {
      if (Country.inText(place) case final country?) return country.code;
    }
    // Where the last travel ended. Changing planes is not arriving.
    for (var i = legs.length - 1; i >= 0; i--) {
      if (dayOf(legs[i].arrives).isAfter(day)) continue;
      final isConnection = i + 1 < legs.length &&
          legs[i + 1].departs.difference(legs[i].arrives).inHours < 24;
      if (isConnection) continue;
      if (Country.inText(legs[i].to) case final country?) return country.code;
    }
    return destination;
  }

  for (final date in trip.daysList) {
    final named = <String>[];
    final places = <String>[];
    for (final place in trip.getCustomLocationsForDate(date) ?? const []) {
      final country = Country.byName(place);
      country == null ? places.add(place) : named.add(country.code);
    }
    final chosen = trip.countriesOn(date);
    final main = chosen.firstOrNull ?? workOut(date, named, places);
    days.add(DayCountries(
      date,
      {?main, ...chosen, ...named}.toList(),
      places,
      isChosen: chosen.isNotEmpty,
    ));
  }
  return days;
}

bool isSameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The countries of a trip in the order it gets there, each once
List<CountryVisit> visitsOf(List<DayCountries> days) {
  final visits = <String, List<({DateTime from, DateTime until})>>{};
  for (final day in days) {
    for (final code in day.codes) {
      final periods = visits.putIfAbsent(code, () => []);
      if (periods.isNotEmpty &&
          daysBetween(periods.last.until, day.date) == 1) {
        final from = periods.removeLast().from;
        periods.add((from: from, until: day.date));
      } else {
        periods.add((from: day.date, until: day.date));
      }
    }
  }
  return [
    for (final MapEntry(:key, :value) in visits.entries)
      CountryVisit(key, value),
  ];
}

/// Days in a row with the same main country, for checking them once. [code] is
/// null for days that need one.
List<({String? code, List<DayCountries> days})> mainCountryRuns(
    List<DayCountries> days) {
  final runs = <({String? code, List<DayCountries> days})>[];
  for (final day in days) {
    if (runs.isNotEmpty && runs.last.code == day.main) {
      runs.last.days.add(day);
    } else {
      runs.add((code: day.main, days: [day]));
    }
  }
  return runs;
}

/// What to save so that [date] has [main] and [others] as its countries. With
/// [nextDays], also the days after it, until the one where the country that
/// [date] had before ends. Their other countries stay.
Map<DateTime, List<String>> countriesToSave(
  List<DayCountries> days, {
  required DateTime date,
  required String main,
  List<String> others = const [],
  bool nextDays = false,
}) {
  final at = days.indexWhere((d) => isSameDate(d.date, date));
  final result = {
    date: {main, ...others}.toList(),
  };
  if (!nextDays || at < 0) return result;
  final before = days[at].main;
  for (final day in days.skip(at + 1)) {
    if (day.main != before) break;
    result[day.date] = {
      main,
      ...day.others.where((c) => c != before),
    }.toList();
  }
  return result;
}
