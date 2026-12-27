import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import 'trip_providers.dart';

/// Whose flight, stay or activity it is, and who of the group takes part
typedef PlanOwner = ({
  String id,
  String tripId,
  bool isGroupItem,
  String? groupId,
  String? ownerTripId,
  bool ownedByCoordinators,
  String? ownerPartyName,
  List<String>? participantTripIds,
  List<String> excludedTripIds,
});

PlanOwner ownerOf(Object item) => switch (item) {
      final Flight i => (
          id: i.id,
          tripId: i.tripId,
          isGroupItem: i.isGroupItem,
          groupId: i.groupId,
          ownerTripId: i.ownerTripId,
          ownedByCoordinators: i.ownedByCoordinators,
          ownerPartyName: i.ownerPartyName,
          participantTripIds: i.participantTripIds,
          excludedTripIds: i.excludedTripIds,
        ),
      final Stay i => (
          id: i.id,
          tripId: i.tripId,
          isGroupItem: i.isGroupItem,
          groupId: i.groupId,
          ownerTripId: i.ownerTripId,
          ownedByCoordinators: i.ownedByCoordinators,
          ownerPartyName: i.ownerPartyName,
          participantTripIds: i.participantTripIds,
          excludedTripIds: i.excludedTripIds,
        ),
      final Activity i => (
          id: i.id,
          tripId: i.tripId,
          isGroupItem: i.isGroupItem,
          groupId: i.groupId,
          ownerTripId: i.ownerTripId,
          ownedByCoordinators: i.ownedByCoordinators,
          ownerPartyName: i.ownerPartyName,
          participantTripIds: i.participantTripIds,
          excludedTripIds: i.excludedTripIds,
        ),
      _ => throw ArgumentError.value(item),
    };

extension PlanOwnership on PlanOwner {
  /// Whether it belongs to [tripId], or to the coordinators while the user
  /// [coordinates]. Who may edit that trip is another question.
  bool isOf(String? tripId, {required bool coordinates}) => !isGroupItem
      ? this.tripId == tripId
      : ownedByCoordinators
          ? coordinates
          : ownerTripId == tripId;
}

/// Changes to flights, stays and activities that several screens offer, for
/// items of the trip and of its group alike.
class PlanActions {
  final Ref _ref;
  const PlanActions(this._ref);

  TripRepository get _repo => _ref.read(tripRepositoryProvider);

  Future<void> save(Object item) => switch (item) {
        final Flight f => f.isGroupItem
            ? _repo.updateGroupFlight(f)
            : _repo.updateFlight(f),
        final Stay s =>
          s.isGroupItem ? _repo.updateGroupStay(s) : _repo.updateStay(s),
        final Activity a => a.isGroupItem
            ? _repo.updateGroupActivity(a)
            : _repo.updateActivity(a),
        _ => throw ArgumentError.value(item),
      };

  /// Saves only the notes, and leaves everything else as it is stored.
  Future<void> saveNotes(Object item, String notes) => switch (item) {
        final Trip t => _repo
            .updateTrip(t.copyWith(notes: notes, lastModifiedSource: 'ui')),
        final Flight f =>
          save(f.copyWith(notes: notes, lastModifiedSource: 'ui')),
        final Stay s =>
          save(s.copyWith(notes: notes, lastModifiedSource: 'ui')),
        final Activity a =>
          save(a.copyWith(notes: notes, lastModifiedSource: 'ui')),
        _ => throw ArgumentError.value(item),
      };

  Future<void> delete(Object item) async {
    switch (item) {
      case final Flight f:
        await (f.isGroupItem
            ? _repo.deleteGroupFlight(f.groupId!, f.id)
            : _repo.deleteFlight(_tripOf(f.tripId), f.id));
      case final Stay s:
        await (s.isGroupItem
            ? _repo.deleteGroupStay(s.groupId!, s.id)
            : _repo.deleteStay(_tripOf(s.tripId), s.id));
      case final Activity a:
        if (a.isGroupItem) {
          await _repo.deleteGroupActivity(a.groupId!, a.id);
          return;
        }
        for (final s
            in _ref.read(activeTripStaysProvider).value ?? const <Stay>[]) {
          if (s.linkedActivityIds.contains(a.id)) {
            await save(s.copyWith(
                linkedActivityIds: _without(s.linkedActivityIds, a.id)));
          }
        }
        for (final f in _ref.read(activeTripFlightsProvider).value ??
            const <Flight>[]) {
          if (f.linkedActivityIds.contains(a.id)) {
            await save(f.copyWith(
                linkedActivityIds: _without(f.linkedActivityIds, a.id)));
          }
        }
        await _repo.deleteActivity(_tripOf(a.tripId), a.id);
      default:
        throw ArgumentError.value(item);
    }
  }

  String _tripOf(String tripId) => _ref.read(activeTripProvider)?.id ?? tripId;

  List<String> _without(List<String> ids, String id) =>
      ids.where((i) => i != id).toList();

  /// Links [activity] to the flight or stay it belongs to.
  Future<void> link(Object owner, Activity activity) async {
    switch (owner) {
      case final Flight f:
        await save(f.copyWith(
            linkedActivityIds: {...f.linkedActivityIds, activity.id}.toList()));
        await save(activity.copyWith(flightId: f.id));
      case final Stay s:
        await save(s.copyWith(
            linkedActivityIds: {...s.linkedActivityIds, activity.id}.toList()));
        await save(activity.copyWith(stayId: s.id));
      default:
        throw ArgumentError.value(owner);
    }
  }

  Future<void> unlink(Object owner, Activity activity) async {
    switch (owner) {
      case final Flight f:
        await save(f.copyWith(
            linkedActivityIds: _without(f.linkedActivityIds, activity.id)));
        await save(activity.copyWith(clearFlightId: true));
      case final Stay s:
        await save(s.copyWith(
            linkedActivityIds: _without(s.linkedActivityIds, activity.id)));
        await save(activity.copyWith(clearStayId: true));
      default:
        throw ArgumentError.value(owner);
    }
  }

  /// Shows the item in the plans of all [participants], or of every party of
  /// the group if null. It stays with the party of [trip], or belongs to
  /// everyone who coordinates the group.
  Future<void> shareWithGroup(Trip trip, Object item,
      {List<String>? participants, bool ownedByCoordinators = false}) async {
    final group = trip.groupId!;
    final owner = ownedByCoordinators
        ? coordinatorsPartyName
        : trip.groupPartyName ?? 'You';
    switch (item) {
      case final Flight f:
        await _repo.upgradeFlightToGroup(
            groupId: group,
            flight: f,
            ownerPartyName: owner,
            participantTripIds: participants,
            ownedByCoordinators: ownedByCoordinators);
      case final Stay s:
        await _repo.upgradeStayToGroup(
            groupId: group,
            stay: s,
            ownerPartyName: owner,
            participantTripIds: participants,
            ownedByCoordinators: ownedByCoordinators);
      case final Activity a:
        await _repo.upgradeActivityToGroup(
            groupId: group,
            activity: a,
            ownerPartyName: owner,
            participantTripIds: participants,
            ownedByCoordinators: ownedByCoordinators);
      default:
        throw ArgumentError.value(item);
    }
  }

  /// Takes an item of the group back into [trip] alone.
  Future<void> takeBack(Trip trip, Object item) async {
    switch (item) {
      case final Flight f:
        await _repo.downgradeGroupFlight(
            groupId: f.groupId!, groupFlight: f, targetTripId: trip.id);
      case final Stay s:
        await _repo.downgradeGroupStay(
            groupId: s.groupId!, groupStay: s, targetTripId: trip.id);
      case final Activity a:
        await _repo.downgradeGroupActivity(
            groupId: a.groupId!, groupActivity: a, targetTripId: trip.id);
      default:
        throw ArgumentError.value(item);
    }
  }

  /// Everybody takes part if [ids] is null.
  Future<void> setParticipants(Object item, List<String>? ids) =>
      save(switch (item) {
        final Flight i => i.copyWith(
            participantTripIds: ids, clearParticipantTripIds: ids == null),
        final Stay i => i.copyWith(
            participantTripIds: ids, clearParticipantTripIds: ids == null),
        final Activity i => i.copyWith(
            participantTripIds: ids, clearParticipantTripIds: ids == null),
        _ => throw ArgumentError.value(item),
      });
}

final planActionsProvider = Provider<PlanActions>(PlanActions.new);
