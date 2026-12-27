import '../../models/models.dart';
import 'trip_repository.dart';

/// The group and trip documents that result from linking a trip to a group.
///
/// Shared by every repository so creating, joining and linking apply the same
/// checks and produce the same documents.
class TripGroupLink {
  final TripGroup group;
  final Trip trip;
  final GroupPartySummary party;

  const TripGroupLink._(this.group, this.trip, this.party);

  factory TripGroupLink.build({
    required TripGroup group,
    required Trip trip,
    required String? partyDisplayName,
    required String? partyColorHex,
    required GroupVisibilityDefault defaultVisibility,
    required DateTime now,
    String fallbackPartyName = 'Traveler',
  }) {
    ensureGroupIsActive(group);
    if (trip.isInGroup) {
      throw StateError('"${trip.title}" is already linked to a Group Trip.');
    }
    final name = partyDisplayName?.trim() ?? '';
    final party = GroupPartySummary(
      tripId: trip.id,
      displayName: name.isEmpty ? fallbackPartyName : name,
      colorHex: partyColorHex ?? kGroupPartyColorPalette.first,
      memberIds: const [],
      defaultVisibility: defaultVisibility,
      joinedAt: now,
    ).describing(trip);
    final linkedGroup = group
        .withParties({...group.partyTrips, trip.id: party})
        .copyWith(updatedAt: now);
    final linkedTrip = trip.copyWith(
      groupId: linkedGroup.id,
      groupPartyName: party.displayName,
      groupPartyColor: party.colorHex,
      groupDefaultVisibility: defaultVisibility,
      groupMemberUserIds: linkedGroup.memberUserIds,
      updatedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    return TripGroupLink._(linkedGroup, linkedTrip, party);
  }

  /// For someone who is not in the group yet and can only see its [invite].
  /// [group] then holds just the new party, not the ones already there.
  factory TripGroupLink.fromInvite({
    required GroupInvitePreview invite,
    required Trip trip,
    required String? partyDisplayName,
    required String? partyColorHex,
    required GroupVisibilityDefault defaultVisibility,
    required DateTime now,
  }) =>
      TripGroupLink.build(
        group: TripGroup(
          id: invite.groupId,
          title: invite.title,
          destination: invite.destination,
          startDate: invite.startDate,
          endDate: invite.endDate,
          inviteCode: invite.inviteCode,
          createdByUserId: '',
          status: invite.status,
          memberUserIds: const [],
          partyTrips: const {},
          createdAt: now,
          updatedAt: now,
        ),
        trip: trip,
        partyDisplayName: partyDisplayName,
        partyColorHex: partyColorHex,
        defaultVisibility: defaultVisibility,
        now: now,
      );
}

void ensureGroupIsActive(TripGroup? group) {
  if (group == null || group.isDissolved) {
    throw StateError('This Group Trip no longer exists.');
  }
}

void ensureValidGroupDates(DateTime start, DateTime end) {
  if (end.isBefore(start)) {
    throw ArgumentError('The end date must be on or after the start date.');
  }
}

void ensureCanTransferGroup(TripGroup group, String newOwnerUserId) {
  ensureGroupIsActive(group);
  final isCoordinated =
      group.mode == GroupMode.coordinated || group.hasCoordinatedTrips;
  if (isCoordinated || group.coordinators.containsKey(newOwnerUserId)) {
    if (group.isCoordinator(newOwnerUserId)) return;
    throw StateError('Make them a co-manager first.');
  }
  final isLinked =
      group.partyTrips.values.any((p) => p.memberIds.contains(newOwnerUserId));
  if (newOwnerUserId.isEmpty || !isLinked) {
    throw StateError('Ownership can only be transferred to a linked party.');
  }
}

/// A new trip for travelers, as its coordinators prepare it: owned by the
/// group's owner, with every coordinator on it and nothing shared yet.
TripGroupLink buildCoordinatedTrip({
  required TripGroup group,
  required Trip trip,
  required String partyName,
  required String partyColorHex,
  required DateTime now,
}) {
  if (group.partyTrips.length >= maxTripsPerGroup) {
    throw StateError('A Group Trip can have up to $maxTripsPerGroup trips.');
  }
  final owner = group.effectiveOwnerUserId;
  return TripGroupLink.build(
    group: group,
    trip: trip.copyWith(
      ownerId: owner,
      members: {
        for (final id in group.coordinatorUserIds)
          id: id == owner ? MemberRole.owner : MemberRole.editor,
      },
      isCoordinated: true,
      coordinatorIds: [...group.coordinatorUserIds],
      travelerUserIds: const {},
    ),
    partyDisplayName: partyName,
    partyColorHex: partyColorHex,
    defaultVisibility: GroupVisibilityDefault.private,
    now: now,
  );
}

void ensureHasJoined(Trip trip, String userId) {
  if (!trip.travelerUserIds.containsKey(userId) ||
      trip.getRole(userId) == null) {
    throw StateError('Only someone who joined the trip can own it.');
  }
}

/// The trip once [userId] left it. If they owned it, someone who travels on it
/// owns it now, else the group's owner, else whoever is left.
Trip tripLeftBy(Trip trip, String userId, {String? groupOwnerId}) {
  if (trip.ownerId != userId) return trip.withoutPeople([userId]);
  final others = {...trip.members}..remove(userId);
  final next = trip.travelerUserIds.keys
          .where((id) => id != userId && others.containsKey(id))
          .firstOrNull ??
      (others.containsKey(groupOwnerId)
          ? groupOwnerId
          : nextTripOwner(others));
  if (next == null) throw StateError('Nobody to hand the trip to');
  return trip.ownedBy(next).withoutPeople([userId]);
}

/// The entry of a trip in a group that is handed over. [trip] is null if the
/// previous owner already left it, before being interrupted.
GroupPartySummary transferredParty(
  GroupPartySummary party,
  Trip? trip,
  String oldOwnerUserId,
  String newOwnerUserId, {
  required bool staysCoordinator,
}) {
  if (trip != null) return party.describing(trip);
  return party.copyWith(
    memberIds: {
      for (final id in party.memberIds)
        if (staysCoordinator || id != oldOwnerUserId) id,
      newOwnerUserId,
    }.toList(),
    tripOwnerId:
        party.tripOwnerId == oldOwnerUserId ? newOwnerUserId : null,
  );
}

/// The group once it is handed to [newOwnerUserId].
TripGroup transferredGroup(
  TripGroup group,
  String newOwnerUserId, {
  required bool staysCoordinator,
  required DateTime now,
}) {
  final old = group.effectiveOwnerUserId;
  final leaves = !staysCoordinator && group.coordinators.containsKey(old);
  return group
      .copyWith(
        ownerUserId: newOwnerUserId,
        coordinators:
            leaves ? ({...group.coordinators}..remove(old)) : group.coordinators,
        updatedAt: now,
      )
      .withParties(group.partyTrips);
}

/// A coordinated trip once its group is handed over, or null if nothing
/// changes. Trips that travelers own keep their owner.
Trip? transferredTrip(
  Trip trip,
  String oldOwnerUserId,
  String newOwnerUserId, {
  required bool staysCoordinator,
}) {
  if (!trip.isCoordinated) return null;
  var after = trip;
  if (trip.ownerId == oldOwnerUserId &&
      trip.coordinatorIds.contains(oldOwnerUserId)) {
    if (trip.getRole(newOwnerUserId) == null) {
      after = after.copyWith(
        members: {...after.members, newOwnerUserId: MemberRole.editor},
        coordinatorIds: [...after.coordinatorIds, newOwnerUserId],
      );
    }
    after = after.ownedBy(newOwnerUserId);
  }
  if (!staysCoordinator && after.coordinatorIds.contains(oldOwnerUserId)) {
    after = after.withoutPeople([oldOwnerUserId]);
  }
  return identical(after, trip) ? null : after;
}

List<TripGroup> sortGroupTrips(Iterable<TripGroup> groups) {
  return groups.toList()
    ..sort((a, b) {
      final byDate = a.startDate.compareTo(b.startDate);
      return byDate != 0
          ? byDate
          : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
}
