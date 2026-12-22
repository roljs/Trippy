import '../../models/models.dart';
import '../theme/tide.dart';

/// Helper to extract canonical city names and consistently map colors
/// for stays, flights, and itinerary rows.
class CityColorHelper {
  /// Overnight flights
  static const flightPalette = PlacePalette.flight;
  static const flightPastel = PlacePalette.flight;

  /// Places without a city
  static const neutralPastel = PlacePalette.neutral;

  /// Extracts the canonical city name for a given [Stay].
  /// Returns null if the stay is an overnight flight.
  static String? extractCityForStay(Stay stay) {
    if (stay.type == StayType.overnightFlight || stay.overnightFlight != null) {
      return null;
    }

    final addr = stay.address?.toLowerCase() ?? '';
    final name = stay.name.toLowerCase();

    // Check specific known cities
    if (addr.contains('tokyo') || name.contains('tokyo')) return 'Tokyo';
    if (addr.contains('nikko') || name.contains('nikko')) return 'Nikko';
    if (addr.contains('halong') || addr.contains('ha long') || name.contains('halong') || name.contains('ha long')) {
      return 'Ha Long Bay';
    }
    if (addr.contains('hanoi') || name.contains('hanoi')) return 'Hanoi';
    if (addr.contains('ninh bin') || name.contains('ninh bin') || addr.contains('xuan son') || name.contains('xuan son')) return 'Ninh Binh';
    if (addr.contains('ayutthaya') || name.contains('ayutthaya')) return 'Ayutthaya';
    if (addr.contains('siem reap') || addr.contains('angkor') || name.contains('siem reap') || name.contains('angkor')) {
      return 'Siem Reap';
    }
    if (addr.contains('bangkok') || name.contains('bangkok')) return 'Bangkok';
    if (addr.contains('singapore') || addr.contains('singapur') || name.contains('singapore') || name.contains('singapur')) {
      return 'Singapore';
    }
    if (addr.contains('seoul') || addr.contains('corea') || addr.contains('korea') || name.contains('seoul')) {
      return 'Seoul';
    }
    if (addr.contains('seattle') || name.contains('seattle')) return 'Seattle';
    if (addr.contains('kyoto') || name.contains('kyoto')) return 'Kyoto';
    if (addr.contains('osaka') || name.contains('osaka')) return 'Osaka';

    // Fallback: parse address segments (e.g. "Hoan Kiem, Hanoi, Vietnam")
    if (stay.address != null && stay.address!.isNotEmpty) {
      final parts = stay.address!.split(',');
      if (parts.length >= 2) {
        return parts[parts.length - 2].trim();
      }
      return parts.first.trim();
    }

    return stay.name.trim();
  }

  /// Returns the deterministic [PlacePalette] for a given city.
  /// Stays in the SAME city will ALWAYS get the exact same palette.
  /// Flights get [PlacePalette.flight].
  static PlacePalette getStayPalette({
    required Stay? stay,
    List<Stay>? allStaysInTrip,
  }) {
    if (stay == null) {
      return PlacePalette.city1;
    }

    if (stay.type == StayType.overnightFlight || stay.overnightFlight != null) {
      return flightPalette;
    }

    final city = extractCityForStay(stay);
    if (city == null || city.isEmpty) {
      return PlacePalette.city1;
    }

    return getPaletteForCity(city, allStaysInTrip: allStaysInTrip);
  }

  /// Returns the deterministic [PlacePalette] for a city name.
  static PlacePalette getPaletteForCity(
    String city, {
    List<Stay>? allStaysInTrip,
  }) {
    final lower = city.toLowerCase();

    // If allStaysInTrip is provided, assign indexes based on order of appearance of cities
    if (allStaysInTrip != null && allStaysInTrip.isNotEmpty) {
      final seenCities = <String>[];
      for (final s in allStaysInTrip) {
        final c = extractCityForStay(s);
        if (c != null && c.isNotEmpty) {
          final cLower = c.toLowerCase();
          if (!seenCities.contains(cLower)) {
            seenCities.add(cLower);
          }
        }
      }
      final cityIdx = seenCities.indexOf(lower);
      if (cityIdx >= 0) {
        return PlacePalette.city(cityIdx);
      }
    }

    return getPastelColorForCity(city);
  }

  static const _aliases = {
    'halong bay': 'ha long bay',
    'ninh bin': 'ninh binh',
    'singapur': 'singapore',
    'corea': 'seoul',
    'korea': 'seoul',
    'angkor': 'siem reap',
  };

  /// The palette of a city that is known only by its name.
  static PlacePalette getPastelColorForCity(String city) {
    var name = city.toLowerCase().trim();
    for (final MapEntry(:key, :value) in _aliases.entries) {
      if (name.contains(key)) name = value;
    }
    return PlacePalette.city(name.codeUnits.fold(0, (sum, cu) => sum + cu));
  }

  /// Extracts the chronologically FIRST city from a day summary.
  /// If the day contains multiple places (e.g. "Tokyo, Nikko" or "Siem Reap, Bangkok"),
  /// returns the first city visited.
  /// If the day is an overnight flight transit (e.g. "Volar" or "Avión"), returns null.
  static String? extractFirstCityForDay({
    required String placesToVisit,
    required String sleepAt,
    required String? previousSleepAt,
    required List<Flight> dayFlights,
    required List<Activity> dayActivities,
  }) {
    // Check if purely a flight day (e.g. Day 1 "Volar", "Avión")
    final pLower = placesToVisit.toLowerCase().trim();
    if (pLower == 'volar' || pLower == 'fly' || pLower == 'flight') {
      return null;
    }

    // Split places by comma
    final rawPlaces = placesToVisit.split(',').map((s) => s.trim()).toList();
    final nonFlightPlaces = rawPlaces.where((p) {
      final l = p.toLowerCase();
      return p.isNotEmpty &&
          l != 'volar' &&
          l != 'fly' &&
          l != 'avion' &&
          l != 'avión' &&
          l != 'flight';
    }).toList();

    if (nonFlightPlaces.isNotEmpty) {
      return nonFlightPlaces.first;
    }

    // Check where waking up (previous night's sleep)
    if (previousSleepAt != null &&
        previousSleepAt.isNotEmpty &&
        previousSleepAt != 'Avión' &&
        previousSleepAt != 'Flight') {
      return previousSleepAt;
    }

    // Check today's sleep
    if (sleepAt.isNotEmpty && sleepAt != 'Avión' && sleepAt != 'Flight') {
      return sleepAt;
    }

    return null;
  }
}
