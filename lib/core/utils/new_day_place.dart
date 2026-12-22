import '../../models/models.dart';
import 'city_color_helper.dart';
import 'location_inference_helper.dart';

/// A city that [place] is in and that the places of [date] do not cover yet,
/// with the places the day has once it is added. Null if there is nothing to
/// ask: the day, its stays, its flights or the trip already say so.
({String city, List<String> dayLocations})? newPlaceForDay({
  required Trip trip,
  required DateTime date,
  required String place,
  required List<Stay> stays,
  required List<Flight> flights,
}) {
  if (place.trim().isEmpty) return null;
  final defaultCountry = LocationInferenceHelper.inferTargetCountryForDay(
    date: date,
    flights: flights,
    activities: [],
    tripDestination: trip.destination,
  );
  final city = LocationInferenceHelper.extractCityCandidate(
    place,
    defaultCountry: defaultCountry,
    trip: trip,
    stays: stays,
    flights: flights,
  );
  if (city == null || city.trim().isEmpty) return null;

  final wanted = city.trim().toLowerCase();
  bool same(String? other) {
    final name = other?.trim().toLowerCase() ?? '';
    return name.isNotEmpty && (name.contains(wanted) || wanted.contains(name));
  }

  final day = DateTime(date.year, date.month, date.day);
  DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
  final existing = trip.dayLocations[Trip.dateToKey(date)] ?? const <String>[];
  if (existing.any((l) =>
      l.trim().toLowerCase().contains(wanted) ||
      wanted.contains(l.trim().toLowerCase()))) {
    return null;
  }
  if (wanted == defaultCountry.trim().toLowerCase()) return null;

  final staysThen = stays.where((s) =>
      !day.isBefore(dayOf(s.checkInDate)) &&
      !day.isAfter(dayOf(s.checkOutDate)));
  if (staysThen.any((s) => same(CityColorHelper.extractCityForStay(s)))) {
    return null;
  }

  final flightsThen = flights.where((f) =>
      dayOf(f.departureTime) == day || dayOf(f.arrivalTime) == day);
  if (flightsThen.any((f) =>
      same(LocationInferenceHelper.extractCityFromAirportString(
          f.departureAirport)) ||
      same(LocationInferenceHelper.extractCityFromAirportString(
          f.arrivalAirport)))) {
    return null;
  }

  if (existing.isEmpty &&
      staysThen.isEmpty &&
      trip.destination.trim().toLowerCase().contains(wanted)) {
    return null;
  }

  return (
    city: city,
    dayLocations: {
      ...existing.where((l) =>
          l.trim().toLowerCase() != defaultCountry.trim().toLowerCase()),
      city,
    }.toList(),
  );
}
