import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/logistics/group_logistics.dart';
import '../models/models.dart';
import 'group_documents.dart';
import 'group_trip_providers.dart';
import 'travel_wallet_providers.dart';
import 'trip_providers.dart';

export '../core/logistics/group_logistics.dart';

// Plans of a trip the user is on, whichever trip is open
final _flights = StreamProvider.autoDispose.family<List<Flight>, String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchFlights(id));
final _stays = StreamProvider.autoDispose.family<List<Stay>, String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchStays(id));
final _activities = StreamProvider.autoDispose.family<List<Activity>, String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchActivities(id));
final _loaded = StreamProvider.autoDispose
    .family<bool, ({String id, bool ofGroup})>((ref, key) => ref
        .watch(tripRepositoryProvider)
        .watchPlansLoaded(key.id, ofGroup: key.ofGroup));

typedef PartyKey = ({String groupId, String tripId});

/// One party. Apart from the others, so that a change to one trip of 50 does
/// not work out all of them again.
final partyPlansProvider =
    Provider.autoDispose.family<PartyPlans?, PartyKey>((ref, key) {
  final (:groupId, :tripId) = key;
  final party = ref.watch(userGroupTripsProvider.select((groups) => groups.value
      ?.where((g) => g.id == groupId)
      .firstOrNull
      ?.partyTrips[tripId]));
  if (party == null) return null;
  final trip = ref.watch(userTripsProvider.select(
      (trips) => trips.value?.where((t) => t.id == tripId).firstOrNull));
  final userId = ref.watch(currentUserIdProvider);
  final flights = ref.watch(
      trip != null ? _flights(tripId) : peerVisibleFlightsProvider(tripId));
  final stays = ref
      .watch(trip != null ? _stays(tripId) : peerVisibleStaysProvider(tripId));
  final activities = ref.watch(trip != null
      ? _activities(tripId)
      : peerVisibleActivitiesProvider(tripId));
  final groupFlights = ref.watch(groupFlightsProvider(groupId));
  final groupStays = ref.watch(groupStaysProvider(groupId));
  final groupActivities = ref.watch(groupActivitiesProvider(groupId));
  final here = [
    if (trip != null) ref.watch(_loaded((id: tripId, ofGroup: false))),
    ref.watch(_loaded((id: groupId, ofGroup: true))),
  ];
  final parts = <AsyncValue<Object?>>[
    flights,
    stays,
    activities,
    groupFlights,
    groupStays,
    groupActivities,
    ...here,
  ];
  return PartyPlans(
    tripId: tripId,
    name: party.displayName,
    colorHex: party.colorHex,
    start: trip?.startDate ?? party.tripStartDate,
    end: trip?.endDate ?? party.tripEndDate,
    journeyNotNeeded: trip?.journeyNotNeeded ?? const [],
    seesAll: trip != null,
    canEdit: trip?.canUserEdit(userId) ?? false,
    isLoading: parts.any((p) => !p.hasValue && !p.hasError) ||
        here.any((p) => p.value == false),
    hasFailed: parts.any((p) => p.hasError),
    flights: [
      ...?flights.value,
      ...?groupFlights.value?.where((f) => f.appliesToParty(tripId)),
    ],
    stays: [
      ...?stays.value,
      ...?groupStays.value?.where((s) => s.appliesToParty(tripId)),
    ],
    activities: [
      ...?activities.value,
      ...?groupActivities.value?.where((a) => a.appliesToParty(tripId)),
    ],
  );
});

final _gapsProvider = Provider.autoDispose
    .family<List<LogisticsGap>, PartyKey>((ref, key) {
  final party = ref.watch(partyPlansProvider(key));
  return party == null
      ? const []
      : gapsOf(party,
          today: ref.watch(currentTimeProvider),
          documents: ref.watch(documentsGapProvider(key)));
});

/// The parties of a group with their plans, in the order they joined. Empty
/// while the group itself is not known. Loads the plans of all trips.
final groupLogisticsProvider =
    Provider.autoDispose.family<List<PartyPlans>, String>((ref, groupId) {
  final group = ref
      .watch(userGroupTripsProvider)
      .value
      ?.where((g) => g.id == groupId)
      .firstOrNull;
  return [
    for (final party in group?.sortedParties ?? const <GroupPartySummary>[])
      ?ref.watch(
          partyPlansProvider((groupId: groupId, tripId: party.tripId))),
  ];
});

/// What each party of a group still needs, by the id of its trip
final groupGapsProvider = Provider.autoDispose
    .family<Map<String, List<LogisticsGap>>, String>((ref, groupId) => {
          for (final party in ref.watch(groupLogisticsProvider(groupId)))
            party.tripId: ref.watch(
                _gapsProvider((groupId: groupId, tripId: party.tripId))),
        });

/// The trips of a group as one text, which changes only with them
final partyIdsProvider = Provider.autoDispose.family<String, String>(
    (ref, groupId) => ref.watch(userGroupTripsProvider.select((groups) =>
        groups.value
            ?.where((g) => g.id == groupId)
            .firstOrNull
            ?.partyTrips
            .keys
            .join(' ') ??
        '')));
