import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import 'group_trip_providers.dart';
import 'trip_providers.dart';

/// Finishes group deletions on this user's side.
///
/// There is no backend, so when an owner deletes a group with linked parties,
/// each party's own client unlinks its trip and restores the items it owns.
/// State is the list of messages to show, oldest first.
class DissolvedGroupCleanupNotifier extends Notifier<List<String>> {
  /// Work already tried this session, so a rejected write cannot loop.
  Set<String> _attempted = {};
  final Set<String> _deleting = {};

  @override
  List<String> build() {
    // Start over for a different user or repository.
    ref.watch(tripRepositoryProvider);
    ref.watch(currentUserIdProvider);
    _attempted = {};
    ref.listen(userTripsProvider, (_, _) => unawaited(_scan()));
    ref.listen(allUserGroupsProvider, (_, _) => unawaited(_scan()));
    Future.microtask(_scan);
    return const [];
  }

  /// Deletes a group the user owns. Goes through here so the background scan
  /// does not process the same group at the same time.
  Future<void> deleteOwnedGroup(String groupId) async {
    _deleting.add(groupId);
    try {
      await ref.read(tripRepositoryProvider).deleteOrDissolveTripGroup(groupId);
    } finally {
      _deleting.remove(groupId);
    }
  }

  Future<void> _scan() async {
    if (!ref.mounted) return;
    final userId = ref.read(currentUserIdProvider);
    final groups = ref.read(allUserGroupsProvider).value;
    final trips = ref.read(userTripsProvider).value;
    if (userId.isEmpty || groups == null || trips == null) return;
    final repo = ref.read(tripRepositoryProvider);

    final work = <Future<void>>[];
    for (final group in groups) {
      // Retries an interrupted deletion, and removes the group once the last
      // party has finished its own cleanup.
      if (group.isDissolved &&
          group.isOwnedBy(userId) &&
          !_deleting.contains(group.id) &&
          _attempted.add('${group.id}/${group.partyTrips.length}')) {
        work.add(_guard(repo.deleteOrDissolveTripGroup(group.id)));
      }
    }

    final byId = {for (final g in groups) g.id: g};
    for (final trip in trips) {
      final groupId = trip.groupId;
      if (groupId == null || groupId.isEmpty) continue;
      if (!(trip.getRole(userId)?.canEdit ?? false)) continue;
      final group = byId[groupId];
      if (group != null && (!group.isDissolved || group.isOwnedBy(userId))) {
        continue;
      }
      final key = '${trip.id}/$groupId/${group == null ? 'unlisted' : 'gone'}';
      if (_attempted.add(key)) {
        work.add(_guard(_unlink(repo, trip, groupId, group)));
      }
    }
    await Future.wait(work);
  }

  Future<void> _unlink(
    TripRepository repo,
    Trip trip,
    String groupId,
    TripGroup? group,
  ) async {
    bool unlinked;
    try {
      // Does nothing if the group turns out to be active after all.
      unlinked = await repo.cleanupDissolvedGroupForTrip(
        groupId: groupId,
        tripId: trip.id,
      );
    } catch (_) {
      // Another editor of this trip may have finished the cleanup first.
      final latest = await repo.getTripById(trip.id);
      if (latest == null || latest.groupId == groupId) rethrow;
      unlinked = true;
    }
    if (!unlinked || !ref.mounted) return;
    final name = group == null ? 'Your group' : '"${group.title}"';
    state = [
      ...state,
      '$name was deleted by its owner; your trip was unlinked.',
    ];
  }

  /// A failed cleanup is retried next session; the group stays hidden meanwhile.
  Future<void> _guard(Future<void> work) async {
    try {
      await work;
    } catch (e) {
      debugPrint('Dissolved group cleanup failed: $e');
    }
  }
}

final dissolvedGroupCleanupProvider =
    NotifierProvider<DissolvedGroupCleanupNotifier, List<String>>(
  DissolvedGroupCleanupNotifier.new,
);
