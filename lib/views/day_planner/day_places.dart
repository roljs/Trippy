import '../../core/utils/city_color_helper.dart';
import '../../models/models.dart';
import '../plans/plan_parts.dart';

/// Where a day starts or ends
class DayPlace {
  final String title;
  final Stay? stay;
  final Flight? flight;

  /// Nothing is planned for the night.
  final bool isMissing;

  const DayPlace(this.title, {this.stay, this.flight, this.isMissing = false});

  int get documentCount => stay?.documentCount ?? flight?.documentCount ?? 0;

  const DayPlace.missing(this.title)
      : stay = null,
        flight = null,
        isMissing = true;

  DayPlace.inStay(Stay this.stay)
      : title = _stayTitle(stay),
        flight = null,
        isMissing = false;

  DayPlace.onFlight(Flight this.flight)
      : title = 'Flight: ${flightName(flight)}',
        stay = null,
        isMissing = false;

  static String _stayTitle(Stay stay) {
    final city = CityColorHelper.extractCityForStay(stay) ?? '';
    return city.isEmpty || stay.name.contains(city)
        ? stay.name
        : '${stay.name}, $city';
  }

  /// What a map can find. [airport] is the one of the flight.
  String mapQuery(String Function(Flight) airport) {
    if (flight case final flight?) return airport(flight);
    if (stay case final stay?) {
      final address = stay.address?.trim() ?? '';
      return address.isEmpty ? stay.name : address;
    }
    return isMissing ? '' : title;
  }
}

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _nextDay(DateTime day, [int days = 1]) =>
    DateTime(day.year, day.month, day.day + days);

/// Where the traveler sleeps on the night after the day [night]
Stay? stayOnNight(List<Stay> stays, DateTime night) {
  for (final stay in stays) {
    if (!dayOf(stay.checkInDate).isAfter(night) &&
        dayOf(stay.checkOutDate).isAfter(night)) {
      return stay;
    }
  }
  return null;
}

/// Where the traveler wakes up on [date], the day at [dayIndex] of the trip.
DayPlace wakeUpPlace({
  required Trip trip,
  required DateTime date,
  required int dayIndex,
  required List<Stay> stays,
  required List<Flight> flights,
}) {
  final day = dayOf(date);
  if (dayIndex == 0) {
    final start = trip.startLocation?.trim() ?? '';
    if (start.isNotEmpty) return DayPlace(start);
    for (final stay in stays) {
      if (dayOf(stay.checkInDate).isBefore(day)) return DayPlace.inStay(stay);
    }
    return const DayPlace.missing('Not set');
  }
  final stay = stayOnNight(stays, _nextDay(day, -1));
  if (stay != null) return DayPlace.inStay(stay);
  for (final flight in flights) {
    if (flight.isOvernight && isSameDay(flight.arrivalTime, day)) {
      return DayPlace.onFlight(flight);
    }
  }
  return const DayPlace.missing('No stay yet');
}

/// Where the traveler sleeps on the night after [date].
DayPlace sleepPlace({
  required Trip trip,
  required DateTime date,
  required int dayIndex,
  required List<Stay> stays,
  required List<Flight> flights,
}) {
  final day = dayOf(date);
  final stay = stayOnNight(stays, day);
  if (stay != null) return DayPlace.inStay(stay);
  for (final flight in flights) {
    if (isSameDay(flight.departureTime, day) &&
        (flight.isOvernight || dayOf(flight.arrivalTime).isAfter(day))) {
      return DayPlace.onFlight(flight);
    }
  }
  final end = trip.endLocation?.trim() ?? '';
  if (dayIndex == trip.daysCount - 1 && end.isNotEmpty) return DayPlace(end);
  return const DayPlace.missing('No stay yet');
}

/// The flights that are in the air on [date]
List<Flight> flightsDuring(List<Flight> flights, DateTime date) {
  final day = dayOf(date);
  return [
    for (final flight in flights)
      if (!day.isBefore(dayOf(flight.departureTime)) &&
          !day.isAfter(lastDayOf(flight)))
        flight,
  ];
}

/// The day a flight lands on, as the traveler counts it
DateTime lastDayOf(Flight flight) {
  final departs = dayOf(flight.departureTime);
  final arrives = dayOf(flight.arrivalTime);
  if (arrives.isAfter(departs)) return arrives;
  return flight.spansAcrossDays ? _nextDay(departs) : departs;
}
