import '../../models/models.dart';

/// Who takes over a trip from an owner who leaves: the first editor, else the
/// first other member. Null if nobody is left.
String? nextTripOwner(Map<String, Object?> others) {
  for (final MapEntry(:key, :value) in others.entries) {
    if (value == MemberRole.editor || value == MemberRole.editor.name) {
      return key;
    }
  }
  return others.keys.firstOrNull;
}

abstract class TripRepository {
  Stream<List<Trip>> watchTripsForUser(String userId);
  Future<List<Trip>> getTripsForUser(String userId);
  Future<Trip?> getTripById(String tripId);
  Future<Trip?> getTripByInviteCode(String inviteCode);
  Future<Trip> createTrip(Trip trip);
  Future<void> updateTrip(Trip trip);
  Future<void> deleteTrip(String tripId);

  /// Takes [userId] out of a trip that others are in. If they own it, an
  /// editor (or else another member) becomes the owner.
  Future<void> leaveTrip(String tripId, String userId);
  /// False if the code leads nowhere. Throws when offline.
  Future<bool> joinTripWithCode(String inviteCode, String userId);

  /// Makes the code of a trip the user owns work for joining. Codes are looked
  /// up here because nobody else may read the trip itself.
  Future<void> publishTripInvite(Trip trip);

  /// Replaces the code of a trip the user owns; the old one stops working.
  Future<Trip> resetTripInviteCode(Trip trip, String newCode);
  Future<void> updateDayLocations(String tripId, DateTime date, List<String> locations);

  // Stays
  Stream<List<Stay>> watchStays(String tripId);
  Future<List<Stay>> getStays(String tripId);
  Future<void> addStay(Stay stay);
  Future<void> updateStay(Stay stay);
  Future<void> deleteStay(String tripId, String stayId);

  // Activities
  Stream<List<Activity>> watchActivities(String tripId);
  Future<List<Activity>> getActivities(String tripId);
  Future<void> addActivity(Activity activity);
  Future<void> updateActivity(Activity activity);
  Future<void> deleteActivity(String tripId, String activityId);

  // Flights
  Stream<List<Flight>> watchFlights(String tripId);
  Future<List<Flight>> getFlights(String tripId);
  Future<void> addFlight(Flight flight);
  Future<void> updateFlight(Flight flight);
  Future<void> deleteFlight(String tripId, String flightId);

  // Photo albums (links to external albums, never the photos themselves)
  /// Albums kept on the trip itself, which only its members see.
  Stream<List<PhotoAlbum>> watchTripPhotoAlbums(String tripId);

  /// Albums any party shared with the group.
  Stream<List<PhotoAlbum>> watchGroupPhotoAlbums(String groupId);

  /// Adds or updates an album where [PhotoAlbum.groupId] says. Pass the stored
  /// version as [previous] so sharing it, or taking it back, moves it.
  Future<void> savePhotoAlbum(PhotoAlbum album, {PhotoAlbum? previous});
  Future<void> deletePhotoAlbum(PhotoAlbum album);

  /// Makes [album] the primary one, in place of any of [siblings].
  Future<void> setPrimaryPhotoAlbum(
    PhotoAlbum album, {
    required List<PhotoAlbum> siblings,
  });

  // --- Group Trips ---
  /// Every group [userId] is a member of, sorted by start date then title.
  ///
  /// Includes dissolved groups so their trips can be cleaned up; filter them
  /// out before showing the list.
  Stream<List<TripGroup>> watchGroupsForUser(String userId);

  /// Null when the group does not exist or the user is not in it: only members
  /// can read a group. The same goes for [getTripGroup].
  Stream<TripGroup?> watchTripGroup(String groupId);
  Future<TripGroup?> getTripGroup(String groupId);
  Future<GroupInvitePreview?> getGroupInviteByCode(String inviteCode);

  /// Replaces the code of a group the user owns; the old one stops working.
  Future<TripGroup> resetGroupInviteCode(TripGroup group, String newCode);
  Future<TripGroup> createTripGroup({
    required TripGroup group,
    Trip? initialPartyTrip,
    String? partyDisplayName,
    String? partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  });
  Future<TripGroup?> joinTripGroup({
    required String inviteCode,
    required Trip partyTrip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  });

  /// Links [trip] to a group the caller already belongs to. Creates the trip if
  /// it does not exist yet. Throws a [StateError] when the trip is already in a
  /// group or the group was deleted.
  Future<TripGroup> linkTripToGroup({
    required String groupId,
    required Trip trip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  });

  /// Group owner only.
  Future<void> updateTripGroupDetails(
    String groupId, {
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
  });

  /// Group owner only. [newOwnerUserId] must belong to a linked party.
  Future<void> transferGroupOwnership(String groupId, String newOwnerUserId);

  /// Group owner only. Deletes an empty group outright. A group with linked
  /// parties is dissolved: hidden and unjoinable at once, with the owner's own
  /// trips unlinked now and every other trip by
  /// [cleanupDissolvedGroupForTrip] on that party's device. Safe to call again
  /// on a dissolved group, which is deleted once no party is left.
  Future<void> deleteOrDissolveTripGroup(String groupId);

  /// Unlinks [tripId] from a dissolved or missing group, turning the Group
  /// Items it owns back into personal items. Does nothing while the group is
  /// active. Safe to repeat after a partial failure. Returns whether the trip
  /// was unlinked.
  Future<bool> cleanupDissolvedGroupForTrip({
    required String groupId,
    required String tripId,
  });

  Future<void> updatePartyGroupSettings({
    required String groupId,
    required String tripId,
    String? displayName,
    String? colorHex,
    GroupVisibilityDefault? defaultVisibility,
  });
  Future<List<OwnedGroupItemRef>> getOwnedGroupItems(
    String groupId,
    String partyTripId,
  );

  /// Photo albums the party shared go back to its own trip.
  Future<void> leaveTripGroup({
    required String groupId,
    required String tripId,
  });

  // Peer Visible Queries (filters isVisibleToGroup == true for security rules)
  Stream<List<Activity>> watchPeerVisibleActivities(String tripId);
  Stream<List<Stay>> watchPeerVisibleStays(String tripId);
  Stream<List<Flight>> watchPeerVisibleFlights(String tripId);
  Future<List<Activity>> getPeerVisibleActivities(String tripId);
  Future<List<Stay>> getPeerVisibleStays(String tripId);
  Future<List<Flight>> getPeerVisibleFlights(String tripId);

  // Group Items
  Stream<List<Activity>> watchGroupActivities(String groupId);
  Future<List<Activity>> getGroupActivities(String groupId);
  Stream<List<Stay>> watchGroupStays(String groupId);
  Future<List<Stay>> getGroupStays(String groupId);
  Stream<List<Flight>> watchGroupFlights(String groupId);
  Future<List<Flight>> getGroupFlights(String groupId);

  Future<Activity> upgradeActivityToGroup({
    required String groupId,
    required Activity activity,
    required String ownerPartyName,
    List<String>? participantTripIds,
  });
  Future<Stay> upgradeStayToGroup({
    required String groupId,
    required Stay stay,
    required String ownerPartyName,
    List<String>? participantTripIds,
  });
  Future<Flight> upgradeFlightToGroup({
    required String groupId,
    required Flight flight,
    required String ownerPartyName,
    List<String>? participantTripIds,
  });

  Future<void> updateGroupActivity(Activity activity);
  Future<void> deleteGroupActivity(String groupId, String activityId);
  Future<void> updateGroupStay(Stay stay);
  Future<void> deleteGroupStay(String groupId, String stayId);
  Future<void> updateGroupFlight(Flight flight);
  Future<void> deleteGroupFlight(String groupId, String flightId);

  Future<Activity> downgradeGroupActivity({
    required String groupId,
    required Activity groupActivity,
    required String targetTripId,
  });
  Future<Stay> downgradeGroupStay({
    required String groupId,
    required Stay groupStay,
    required String targetTripId,
  });
  Future<Flight> downgradeGroupFlight({
    required String groupId,
    required Flight groupFlight,
    required String targetTripId,
  });

  Future<void> transferGroupItemOwnership({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String newOwnerTripId,
    required String newOwnerPartyName,
  });

  Future<void> setGroupItemParticipation({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
    required bool isParticipating,
  });

  // Shareable Personal Details (party_details) on Group Items
  Stream<GroupPartyDetails?> watchMyGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  });
  Stream<List<GroupPartyDetails>> watchSharedGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
  });
  Future<List<GroupPartyDetails>> getAccessibleGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String myPartyTripId,
  });
  Future<void> saveGroupPartyDetails(GroupPartyDetails details);
  Future<void> deleteGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  });
}
