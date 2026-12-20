import '../../models/models.dart';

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
      memberIds: <String>{trip.ownerId, ...trip.members.keys}.toList(),
      defaultVisibility: defaultVisibility,
      joinedAt: now,
    );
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
  final isLinked =
      group.partyTrips.values.any((p) => p.memberIds.contains(newOwnerUserId));
  if (newOwnerUserId.isEmpty || !isLinked) {
    throw StateError('Ownership can only be transferred to a linked party.');
  }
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
