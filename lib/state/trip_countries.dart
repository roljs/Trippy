import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/logistics/trip_countries.dart';
import 'group_trip_providers.dart';
import 'travel_wallet_providers.dart';
import 'trip_providers.dart';

export '../core/logistics/trip_countries.dart';

/// The countries of each day of the open trip, with the plans of its own and
/// those it shares. Empty without a trip.
final tripCountriesProvider = Provider<List<DayCountries>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null) return const [];
  return countriesByDay(
    trip,
    stays: [
      ...?ref.watch(activeTripStaysProvider).value,
      for (final s in ref.watch(activeGroupStaysProvider))
        if (s.appliesToParty(trip.id)) s,
    ],
    flights: [
      ...?ref.watch(activeTripFlightsProvider).value,
      for (final f in ref.watch(activeGroupFlightsProvider))
        if (f.appliesToParty(trip.id)) f,
    ],
    activities: [
      ...?ref.watch(activeTripActivitiesProvider).value,
      for (final a in ref.watch(activeGroupActivitiesProvider))
        if (a.appliesToParty(trip.id)) a,
    ],
  );
});

/// The countries of the open trip still have to be checked by somebody who can
/// change them: it visits several, or has days without one. Trips with one
/// country are not asked about.
final countriesNeedCheckProvider = Provider<bool>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null ||
      trip.dayCountries.isNotEmpty ||
      !ref.watch(canEditActiveTripProvider)) {
    return false;
  }
  final today = ref.watch(currentTimeProvider);
  if (trip.endDate.isBefore(DateTime(today.year, today.month, today.day))) {
    return false;
  }
  final stays = ref.watch(activeTripStaysProvider).value;
  final flights = ref.watch(activeTripFlightsProvider).value;
  if (stays == null || flights == null) return false;
  if (stays.isEmpty && flights.isEmpty && trip.dayLocations.isEmpty) {
    return false;
  }
  final days = ref.watch(tripCountriesProvider);
  return days.expand((d) => d.codes).toSet().length > 1 ||
      days.any((d) => d.main == null);
});
