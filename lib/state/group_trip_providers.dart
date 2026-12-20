import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/date_formatters.dart';
import '../models/models.dart';
import 'trip_providers.dart';

enum ParticipantLensMode { solo, peek, combine }

class ParticipantLensState {
  final ParticipantLensMode mode;
  final Set<String> selectedTripIds;
  final bool isAllSelected;

  const ParticipantLensState({
    this.mode = ParticipantLensMode.solo,
    this.selectedTripIds = const {},
    this.isAllSelected = false,
  });

  bool get isSolo => mode == ParticipantLensMode.solo;
  bool get isPeek => mode == ParticipantLensMode.peek;
  bool get isCombine => mode == ParticipantLensMode.combine;

  ParticipantLensState copyWith({
    ParticipantLensMode? mode,
    Set<String>? selectedTripIds,
    bool? isAllSelected,
  }) {
    return ParticipantLensState(
      mode: mode ?? this.mode,
      selectedTripIds: selectedTripIds ?? this.selectedTripIds,
      isAllSelected: isAllSelected ?? this.isAllSelected,
    );
  }
}

class ParticipantLensNotifier extends Notifier<ParticipantLensState> {
  @override
  ParticipantLensState build() {
    // Reset to solo whenever active trip switches
    ref.watch(effectiveActiveTripIdProvider);
    return const ParticipantLensState();
  }

  void selectSolo() {
    state = const ParticipantLensState(mode: ParticipantLensMode.solo);
  }

  void peekParty(String tripId, {String? ownTripId}) {
    if (ownTripId != null && tripId == ownTripId) {
      selectSolo();
      return;
    }
    state = ParticipantLensState(
      mode: ParticipantLensMode.peek,
      selectedTripIds: {tripId},
      isAllSelected: false,
    );
  }

  void enterCombineMode(String ownTripId) {
    final current = state.selectedTripIds.isEmpty
        ? {ownTripId}
        : {...state.selectedTripIds, ownTripId};
    state = ParticipantLensState(
      mode: ParticipantLensMode.combine,
      selectedTripIds: current,
      isAllSelected: false,
    );
  }

  void toggleCombineParty(
    String tripId, {
    required String ownTripId,
    required List<String> allPartyTripIds,
  }) {
    final current = state.isCombine
        ? Set<String>.from(state.selectedTripIds)
        : <String>{ownTripId};

    if (current.contains(tripId)) {
      if (current.length <= 1) {
        // Never allow zero selected parties; snap back to solo
        selectSolo();
        return;
      }
      current.remove(tripId);
    } else {
      current.add(tripId);
    }

    if (current.length == 1 && current.first == ownTripId) {
      selectSolo();
      return;
    }

    final isAll = allPartyTripIds.isNotEmpty &&
        allPartyTripIds.every((id) => current.contains(id));

    state = ParticipantLensState(
      mode: ParticipantLensMode.combine,
      selectedTripIds: current,
      isAllSelected: isAll,
    );
  }

  void selectAll(List<String> allPartyTripIds) {
    if (allPartyTripIds.length <= 1) {
      selectSolo();
      return;
    }
    state = ParticipantLensState(
      mode: ParticipantLensMode.combine,
      selectedTripIds: allPartyTripIds.toSet(),
      isAllSelected: true,
    );
  }
}

final participantLensProvider =
    NotifierProvider<ParticipantLensNotifier, ParticipantLensState>(
  ParticipantLensNotifier.new,
);

/// Parses a hex string like "#0D9488" into a Flutter Color safely.
Color parsePartyColor(String? hex, {Color fallback = const Color(0xFF0D9488)}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  final cleaned = hex.trim().replaceFirst('#', '');
  final full = cleaned.length == 6 ? 'FF$cleaned' : cleaned;
  final parsed = int.tryParse(full, radix: 16);
  return parsed != null ? Color(parsed) : fallback;
}

class ScopedItem<T> {
  final T item;
  final String sourceTripId;
  final String partyName;
  final String partyInitials;
  final String colorHex;
  final bool isOwnParty;
  final bool isGroupItem;
  final bool isEditable;

  const ScopedItem({
    required this.item,
    required this.sourceTripId,
    required this.partyName,
    required this.partyInitials,
    required this.colorHex,
    required this.isOwnParty,
    required this.isGroupItem,
    required this.isEditable,
  });

  Color get color => parsePartyColor(colorHex);
}

class EffectiveDateWindow {
  final DateTime startDate;
  final DateTime endDate;
  final DateTime ownStartDate;
  final DateTime ownEndDate;
  final Set<String> expandedGroupDateKeys;

  const EffectiveDateWindow({
    required this.startDate,
    required this.endDate,
    required this.ownStartDate,
    required this.ownEndDate,
    this.expandedGroupDateKeys = const {},
  });

  int get daysCount {
    final sUtc = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final eUtc = DateTime.utc(endDate.year, endDate.month, endDate.day);
    final diff = eUtc.difference(sUtc).inDays + 1;
    return diff > 0 ? diff : 1;
  }

  List<DateTime> get daysList {
    return List.generate(
      daysCount,
      (i) => DateTime(startDate.year, startDate.month, startDate.day + i),
    );
  }

  bool isExpandedGroupDate(DateTime date) =>
      expandedGroupDateKeys.contains(Trip.dateToKey(date));

  bool get hasExpandedDates => expandedGroupDateKeys.isNotEmpty;
}

// Every group the user is a member of, including dissolved ones that still need
// cleanup. Use userGroupTripsProvider for display.
final allUserGroupsProvider = StreamProvider<List<TripGroup>>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  if (userId.isEmpty) return Stream.value(const <TripGroup>[]);
  return ref.watch(tripRepositoryProvider).watchGroupsForUser(userId);
});

// The user's active groups, sorted by start date then title
final userGroupTripsProvider = Provider<AsyncValue<List<TripGroup>>>((ref) {
  return ref.watch(allUserGroupsProvider).whenData(
        (groups) => groups.where((g) => !g.isDissolved).toList(),
      );
});

// Trips the user could link to a group: editable and not in a group yet
final linkableTripsProvider = Provider<List<Trip>>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  return (ref.watch(userTripsProvider).value ?? const <Trip>[])
      .where((t) => !t.isInGroup && (t.getRole(userId)?.canEdit ?? false))
      .toList();
});

// Whether a trip should show group UI. A trip stays linked to a dissolved group
// until it is cleaned up, which a Viewer cannot do.
final tripShowsGroupProvider = Provider.family<bool, String?>((ref, groupId) {
  if (groupId == null || groupId.isEmpty) return false;
  final groups = ref.watch(allUserGroupsProvider).value ?? const <TripGroup>[];
  return !groups.any((g) => g.id == groupId && g.isDissolved);
});

// Active Trip's Group stream (null if solo/couple trip not in a Group, or if the
// group was dissolved)
final activeGroupProvider = StreamProvider<TripGroup?>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null || !trip.isInGroup) {
    return Stream.value(null);
  }
  final groupId = trip.groupId!;
  // Only members can read a group, so look again once the user becomes one.
  ref.watch(allUserGroupsProvider.select(
    (groups) => groups.value?.any((g) => g.id == groupId) ?? false,
  ));
  final repo = ref.watch(tripRepositoryProvider);
  return repo
      .watchTripGroup(groupId)
      .map((group) => group == null || group.isDissolved ? null : group);
});

// Group Item streams keyed by groupId
final groupActivitiesProvider =
    StreamProvider.family<List<Activity>, String>((ref, groupId) {
  if (groupId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchGroupActivities(groupId);
});

final groupStaysProvider =
    StreamProvider.family<List<Stay>, String>((ref, groupId) {
  if (groupId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchGroupStays(groupId);
});

final groupFlightsProvider =
    StreamProvider.family<List<Flight>, String>((ref, groupId) {
  if (groupId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchGroupFlights(groupId);
});

// Peer visible streams keyed by peer tripId (enforces isVisibleToGroup == true)
final peerVisibleActivitiesProvider =
    StreamProvider.family<List<Activity>, String>((ref, tripId) {
  if (tripId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchPeerVisibleActivities(tripId);
});

final peerVisibleStaysProvider =
    StreamProvider.family<List<Stay>, String>((ref, tripId) {
  if (tripId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchPeerVisibleStays(tripId);
});

final peerVisibleFlightsProvider =
    StreamProvider.family<List<Flight>, String>((ref, tripId) {
  if (tripId.isEmpty) return Stream.value(const []);
  return ref.watch(tripRepositoryProvider).watchPeerVisibleFlights(tripId);
});

// Peer trip metadata lookup (for union date range and dayLocations)
final peerTripProvider = FutureProvider.family<Trip?, String>((ref, tripId) {
  if (tripId.isEmpty) return Future.value(null);
  return ref.watch(tripRepositoryProvider).getTripById(tripId);
});

// Convenience providers for active trip's group items
final activeGroupActivitiesProvider = Provider<List<Activity>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null || !trip.isInGroup) return const [];
  if (ref.watch(activeGroupProvider).value == null) return const [];
  return ref.watch(groupActivitiesProvider(trip.groupId!)).value ?? const [];
});

final activeGroupStaysProvider = Provider<List<Stay>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null || !trip.isInGroup) return const [];
  if (ref.watch(activeGroupProvider).value == null) return const [];
  return ref.watch(groupStaysProvider(trip.groupId!)).value ?? const [];
});

final activeGroupFlightsProvider = Provider<List<Flight>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null || !trip.isInGroup) return const [];
  if (ref.watch(activeGroupProvider).value == null) return const [];
  return ref.watch(groupFlightsProvider(trip.groupId!)).value ?? const [];
});

// Effective set of party trip IDs currently in the active Lens
final effectiveLensTripIdsProvider = Provider<List<String>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null) return const [];
  final group = ref.watch(activeGroupProvider).value;
  if (!trip.isInGroup || group == null) return [trip.id];

  final lens = ref.watch(participantLensProvider);
  if (lens.isSolo || lens.selectedTripIds.isEmpty) {
    return [trip.id];
  }
  final validIds = lens.selectedTripIds
      .where((id) => id == trip.id || group.partyTrips.containsKey(id))
      .toList();
  return validIds.isEmpty ? [trip.id] : validIds;
});

GroupPartySummary _resolvePartyMeta(
  String tripId,
  Trip activeTrip,
  TripGroup? group,
) {
  final fromGroup = group?.partyForTrip(tripId);
  if (fromGroup != null) return fromGroup;
  return GroupPartySummary(
    tripId: tripId,
    displayName: tripId == activeTrip.id
        ? (activeTrip.groupPartyName ?? 'You')
        : 'Traveler',
    colorHex: tripId == activeTrip.id
        ? (activeTrip.groupPartyColor ?? kGroupPartyColorPalette.first)
        : kGroupPartyColorPalette[1],
    memberIds: const [],
    joinedAt: activeTrip.createdAt,
  );
}

// Merged lens-scoped Activities
final lensScopedActivitiesProvider = Provider<List<ScopedItem<Activity>>>((ref) {
  final activeTrip = ref.watch(activeTripProvider);
  if (activeTrip == null) return const [];
  final canEdit = ref.watch(canEditActiveTripProvider);
  final group = ref.watch(activeGroupProvider).value;
  final selectedIds = ref.watch(effectiveLensTripIdsProvider);
  final result = <ScopedItem<Activity>>[];

  for (final tid in selectedIds) {
    final party = _resolvePartyMeta(tid, activeTrip, group);
    final isOwn = tid == activeTrip.id;
    final items = isOwn
        ? (ref.watch(activeTripActivitiesProvider).value ?? const <Activity>[])
        : (ref.watch(peerVisibleActivitiesProvider(tid)).value ?? const <Activity>[]);

    for (final act in items) {
      result.add(ScopedItem<Activity>(
        item: act,
        sourceTripId: tid,
        partyName: party.displayName,
        partyInitials: party.initials,
        colorHex: party.colorHex,
        isOwnParty: isOwn,
        isGroupItem: false,
        isEditable: isOwn && canEdit,
      ));
    }
  }

  // Merge Group Activities ONCE if applicable to any selected party
  if (activeTrip.isInGroup && group != null) {
    final groupActs = ref.watch(activeGroupActivitiesProvider);
    for (final ga in groupActs) {
      final appliesToAny = selectedIds.any((tid) => ga.appliesToParty(tid));
      if (!appliesToAny) continue;
      final ownerTripId = ga.ownerTripId ?? ga.tripId;
      final ownerParty = _resolvePartyMeta(ownerTripId, activeTrip, group);
      final isOwnedByMe = ownerTripId == activeTrip.id;
      result.add(ScopedItem<Activity>(
        item: ga,
        sourceTripId: ownerTripId,
        partyName: ga.ownerPartyName ?? ownerParty.displayName,
        partyInitials: ownerParty.initials,
        colorHex: ownerParty.colorHex,
        isOwnParty: isOwnedByMe,
        isGroupItem: true,
        isEditable: isOwnedByMe && canEdit,
      ));
    }
  }

  result.sort((a, b) => a.item.startDateTime.compareTo(b.item.startDateTime));
  return result;
});

// Merged lens-scoped Flights
final lensScopedFlightsProvider = Provider<List<ScopedItem<Flight>>>((ref) {
  final activeTrip = ref.watch(activeTripProvider);
  if (activeTrip == null) return const [];
  final canEdit = ref.watch(canEditActiveTripProvider);
  final group = ref.watch(activeGroupProvider).value;
  final selectedIds = ref.watch(effectiveLensTripIdsProvider);
  final result = <ScopedItem<Flight>>[];

  for (final tid in selectedIds) {
    final party = _resolvePartyMeta(tid, activeTrip, group);
    final isOwn = tid == activeTrip.id;
    final items = isOwn
        ? (ref.watch(activeTripFlightsProvider).value ?? const <Flight>[])
        : (ref.watch(peerVisibleFlightsProvider(tid)).value ?? const <Flight>[]);

    for (final fl in items) {
      result.add(ScopedItem<Flight>(
        item: fl,
        sourceTripId: tid,
        partyName: party.displayName,
        partyInitials: party.initials,
        colorHex: party.colorHex,
        isOwnParty: isOwn,
        isGroupItem: false,
        isEditable: isOwn && canEdit,
      ));
    }
  }

  if (activeTrip.isInGroup && group != null) {
    final groupFlights = ref.watch(activeGroupFlightsProvider);
    for (final gf in groupFlights) {
      final appliesToAny = selectedIds.any((tid) => gf.appliesToParty(tid));
      if (!appliesToAny) continue;
      final ownerTripId = gf.ownerTripId ?? gf.tripId;
      final ownerParty = _resolvePartyMeta(ownerTripId, activeTrip, group);
      final isOwnedByMe = ownerTripId == activeTrip.id;
      result.add(ScopedItem<Flight>(
        item: gf,
        sourceTripId: ownerTripId,
        partyName: gf.ownerPartyName ?? ownerParty.displayName,
        partyInitials: ownerParty.initials,
        colorHex: ownerParty.colorHex,
        isOwnParty: isOwnedByMe,
        isGroupItem: true,
        isEditable: isOwnedByMe && canEdit,
      ));
    }
  }

  result.sort((a, b) => a.item.departureTime.compareTo(b.item.departureTime));
  return result;
});

// Merged lens-scoped Stays (including synthesized overnight flight stays)
final lensScopedStaysProvider = Provider<List<ScopedItem<Stay>>>((ref) {
  final activeTrip = ref.watch(activeTripProvider);
  if (activeTrip == null) return const [];
  final canEdit = ref.watch(canEditActiveTripProvider);
  final group = ref.watch(activeGroupProvider).value;
  final selectedIds = ref.watch(effectiveLensTripIdsProvider);
  final result = <ScopedItem<Stay>>[];

  for (final tid in selectedIds) {
    final party = _resolvePartyMeta(tid, activeTrip, group);
    final isOwn = tid == activeTrip.id;
    final items = isOwn
        ? (ref.watch(activeTripStaysProvider).value ?? const <Stay>[])
        : (ref.watch(peerVisibleStaysProvider(tid)).value ?? const <Stay>[]);

    for (final st in items) {
      result.add(ScopedItem<Stay>(
        item: st,
        sourceTripId: tid,
        partyName: party.displayName,
        partyInitials: party.initials,
        colorHex: party.colorHex,
        isOwnParty: isOwn,
        isGroupItem: false,
        isEditable: isOwn && canEdit,
      ));
    }
  }

  if (activeTrip.isInGroup && group != null) {
    final groupStays = ref.watch(activeGroupStaysProvider);
    for (final gs in groupStays) {
      final appliesToAny = selectedIds.any((tid) => gs.appliesToParty(tid));
      if (!appliesToAny) continue;
      final ownerTripId = gs.ownerTripId ?? gs.tripId;
      final ownerParty = _resolvePartyMeta(ownerTripId, activeTrip, group);
      final isOwnedByMe = ownerTripId == activeTrip.id;
      result.add(ScopedItem<Stay>(
        item: gs,
        sourceTripId: ownerTripId,
        partyName: gs.ownerPartyName ?? ownerParty.displayName,
        partyInitials: ownerParty.initials,
        colorHex: ownerParty.colorHex,
        isOwnParty: isOwnedByMe,
        isGroupItem: true,
        isEditable: isOwnedByMe && canEdit,
      ));
    }
  }

  // Synthesize overnight flight stays for scoped flights marked isNightStay
  final scopedFlights = ref.watch(lensScopedFlightsProvider);
  for (final sf in scopedFlights) {
    final flight = sf.item;
    if (!flight.isNightStay) continue;
    final alreadyPresent = result.any((s) =>
        s.item.overnightFlight?.id == flight.id ||
        s.item.id == 'stay_flight_${flight.id}');
    if (alreadyPresent) continue;

    final checkInD = DateTime(
      flight.departureTime.year,
      flight.departureTime.month,
      flight.departureTime.day,
    );
    final checkOutD = DateTime(
      flight.arrivalTime.year,
      flight.arrivalTime.month,
      flight.arrivalTime.day,
    );
    final finalCheckOut =
        checkOutD.isAfter(checkInD) ? checkOutD : checkInD.add(const Duration(days: 1));

    result.add(ScopedItem<Stay>(
      item: Stay(
        id: 'stay_flight_${flight.id}',
        tripId: flight.tripId,
        type: StayType.overnightFlight,
        name: '${flight.airline} ${flight.flightNumber}'.trim(),
        address: '${flight.departureAirport} → ${flight.arrivalAirport}',
        checkInDate: checkInD,
        checkInTime: DateFormatters.time24.format(flight.departureTime),
        checkOutDate: finalCheckOut,
        checkOutTime: DateFormatters.time24.format(flight.arrivalTime),
        confirmationCode: flight.bookingRef,
        notes: flight.notes,
        overnightFlight: flight,
        groupId: flight.groupId,
        ownerTripId: flight.ownerTripId,
        ownerPartyName: flight.ownerPartyName,
      ),
      sourceTripId: sf.sourceTripId,
      partyName: sf.partyName,
      partyInitials: sf.partyInitials,
      colorHex: sf.colorHex,
      isOwnParty: sf.isOwnParty,
      isGroupItem: sf.isGroupItem,
      isEditable: sf.isEditable,
    ));
  }

  result.sort((a, b) {
    final cmp = a.item.checkInDate.compareTo(b.item.checkInDate);
    if (cmp != 0) return cmp;
    return (a.item.checkInTime ?? '').compareTo(b.item.checkInTime ?? '');
  });
  return result;
});

// Plain lists derived from lens-scoped providers for seamless view integration
final lensActivitiesProvider = Provider<List<Activity>>(
  (ref) => ref.watch(lensScopedActivitiesProvider).map((s) => s.item).toList(),
);

final lensStaysProvider = Provider<List<Stay>>(
  (ref) => ref.watch(lensScopedStaysProvider).map((s) => s.item).toList(),
);

final lensFlightsProvider = Provider<List<Flight>>(
  (ref) => ref.watch(lensScopedFlightsProvider).map((s) => s.item).toList(),
);

final lensActivitiesByDayProvider =
    Provider<Map<DateTime, List<ScopedItem<Activity>>>>((ref) {
  final scoped = ref.watch(lensScopedActivitiesProvider);
  final map = <DateTime, List<ScopedItem<Activity>>>{};
  for (final sa in scoped) {
    final key = DateTime(sa.item.date.year, sa.item.date.month, sa.item.date.day);
    map.putIfAbsent(key, () => []).add(sa);
  }
  for (final list in map.values) {
    list.sort((a, b) => a.item.startDateTime.compareTo(b.item.startDateTime));
  }
  return map;
});

// Effective date window covering active trip + expanded Group Item dates + union of selected peers
final lensEffectiveDateWindowProvider = Provider<EffectiveDateWindow?>((ref) {
  final activeTrip = ref.watch(activeTripProvider);
  if (activeTrip == null) return null;

  final ownStart = DateTime(
    activeTrip.startDate.year,
    activeTrip.startDate.month,
    activeTrip.startDate.day,
  );
  final ownEnd = DateTime(
    activeTrip.endDate.year,
    activeTrip.endDate.month,
    activeTrip.endDate.day,
  );

  DateTime minDate = ownStart;
  DateTime maxDate = ownEnd;

  void includeDate(DateTime d) {
    final norm = DateTime(d.year, d.month, d.day);
    if (norm.isBefore(minDate)) minDate = norm;
    if (norm.isAfter(maxDate)) maxDate = norm;
  }

  final selectedIds = ref.watch(effectiveLensTripIdsProvider);
  for (final tid in selectedIds) {
    if (tid == activeTrip.id) continue;
    final peerTrip = ref.watch(peerTripProvider(tid)).value;
    if (peerTrip != null) {
      includeDate(peerTrip.startDate);
      includeDate(peerTrip.endDate);
    }
  }

  // Expand dates for any active Group Items or visible peer items in current lens
  for (final sa in ref.watch(lensScopedActivitiesProvider)) {
    if (sa.isGroupItem || !sa.isOwnParty) {
      includeDate(sa.item.date);
    }
  }
  for (final ss in ref.watch(lensScopedStaysProvider)) {
    if (ss.isGroupItem || !ss.isOwnParty) {
      includeDate(ss.item.checkInDate);
      includeDate(ss.item.checkOutDate);
    }
  }
  for (final sf in ref.watch(lensScopedFlightsProvider)) {
    if (sf.isGroupItem || !sf.isOwnParty) {
      includeDate(sf.item.departureTime);
      includeDate(sf.item.arrivalTime);
    }
  }

  final expandedKeys = <String>{};
  final totalDays = DateTime.utc(maxDate.year, maxDate.month, maxDate.day)
          .difference(DateTime.utc(minDate.year, minDate.month, minDate.day))
          .inDays +
      1;
  for (int i = 0; i < totalDays; i++) {
    final d = DateTime(minDate.year, minDate.month, minDate.day + i);
    if (d.isBefore(ownStart) || d.isAfter(ownEnd)) {
      expandedKeys.add(Trip.dateToKey(d));
    }
  }

  return EffectiveDateWindow(
    startDate: minDate,
    endDate: maxDate,
    ownStartDate: ownStart,
    ownEndDate: ownEnd,
    expandedGroupDateKeys: expandedKeys,
  );
});

// Shareable Personal Details stream providers
typedef GroupPartyDetailsKey = ({
  String groupId,
  GroupItemType itemType,
  String itemId,
  String partyTripId,
});

typedef SharedPartyDetailsKey = ({
  String groupId,
  GroupItemType itemType,
  String itemId,
});

final myGroupPartyDetailsProvider = StreamProvider.family<
    GroupPartyDetails?, GroupPartyDetailsKey>((ref, key) {
  return ref.watch(tripRepositoryProvider).watchMyGroupPartyDetails(
        groupId: key.groupId,
        itemType: key.itemType,
        itemId: key.itemId,
        partyTripId: key.partyTripId,
      );
});

final sharedGroupPartyDetailsProvider = StreamProvider.family<
    List<GroupPartyDetails>, SharedPartyDetailsKey>((ref, key) {
  return ref.watch(tripRepositoryProvider).watchSharedGroupPartyDetails(
        groupId: key.groupId,
        itemType: key.itemType,
        itemId: key.itemId,
      );
});
