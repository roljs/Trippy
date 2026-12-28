import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import 'travel_documents.dart';
import 'trip_providers.dart';

/// Takes out what belongs to a user whose account is being deleted, as the
/// App Store asks.
///
/// - Trips only they are in are deleted, with their documents.
/// - Trips others are in stay with those others: the user leaves them, and
///   if they owned one, an editor (or else another member) owns it now.
/// - Groups they started go to the co-manager who has been one the longest,
///   with the trips made for travelers. Without a co-manager they are deleted,
///   or dissolved if other parties are in them, as when deleting by hand.
/// - Assistants they connected and keys they made stop working.
class AccountDeletion {
  final TripRepository trips;

  /// Deletes stored documents by their download links. Each may fail alone.
  final Future<void> Function(Iterable<String> urls) removeFiles;

  /// Removes connected assistants, keys and other files of the user
  final Future<void> Function(String userId) removeOwnData;

  /// Removes passports, and travel documents that are for the user in any
  /// trip. If it fails, nothing else is deleted, so that no passport stays
  /// behind without anybody who can remove it.
  final Future<void> Function() removeTravelDocuments;

  /// Removes the travel documents of a trip that is gone or was left. The
  /// server does it by itself within a day if this fails.
  final Future<void> Function(String tripId) tidyTravelDocuments;

  AccountDeletion({
    required this.trips,
    required this.removeFiles,
    required this.removeOwnData,
    required this.removeTravelDocuments,
    required this.tidyTravelDocuments,
  });

  Future<void> removeData(String userId) async {
    await removeTravelDocuments();
    final groups = await trips.watchGroupsForUser(userId).first;
    for (final group in groups) {
      if (!group.isOwnedBy(userId)) {
        if (group.isCoordinator(userId) && !group.isDissolved) {
          await _tryTo('leave the coordinators of ${group.id}',
              () => trips.removeCoordinator(group.id, userId));
        }
        continue;
      }
      final next = nextGroupOwner(group);
      if (next != null) {
        // Not tried like the rest: going on without it would delete the trips
        // of others.
        await trips.transferGroupOwnership(group.id, next,
            staysCoordinator: false);
        continue;
      }
      await _tryTo('delete group ${group.id}',
          () => trips.deleteOrDissolveTripGroup(group.id));
    }

    for (final trip in await trips.getTripsForUser(userId)) {
      final others = {
        for (final MapEntry(:key, :value) in trip.members.entries)
          if (key != userId) key: value,
      };
      if (trip.ownerId == userId && others.isEmpty) {
        if (trip.groupId case final groupId? when groupId.isNotEmpty) {
          await _tryTo('leave group $groupId',
              () => trips.leaveTripGroup(groupId: groupId, tripId: trip.id));
        }
        // Before the trip, while storage still lets its owner delete them
        await removeFiles(await _documentsOf(trip));
        await trips.deleteTrip(trip.id);
        await tidyTravelDocuments(trip.id);
      } else if (trip.getRole(userId) != null) {
        await trips.leaveTrip(trip.id, userId);
      }
    }

    await removeOwnData(userId);
  }

  Future<List<String>> _documentsOf(Trip trip) async {
    final found = [...trip.attachments];
    try {
      for (final stay in await trips.getStays(trip.id)) {
        found.addAll(stay.attachments);
      }
      for (final flight in await trips.getFlights(trip.id)) {
        found.addAll(flight.attachments);
      }
      for (final activity in await trips.getActivities(trip.id)) {
        found.addAll(activity.attachments);
      }
    } catch (e) {
      debugPrint('Could not list the documents of ${trip.id}: $e');
    }
    return found;
  }

  /// Something that may already be gone, or that a group's other parties
  /// finish on their side, must not stop the rest.
  static Future<void> _tryTo(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Could not $what: $e');
    }
  }
}

Future<void> _removeStoredFiles(Iterable<String> urls) async {
  for (final url in urls) {
    if (!url.contains('firebasestorage') && !url.startsWith('gs://')) continue;
    try {
      await FirebaseStorage.instance.refFromURL(url).delete();
    } catch (e) {
      debugPrint('Could not delete a document: $e');
    }
  }
}

Future<void> _removeOwnData(String userId) async {
  final store = FirebaseFirestore.instance;
  for (final collection in ['mcp_api_keys', 'mcp_connections']) {
    final found =
        await store.collection(collection).where('userId', isEqualTo: userId).get();
    for (final doc in found.docs) {
      await doc.reference.delete();
    }
  }
  try {
    final own = await FirebaseStorage.instance
        .ref('users/$userId/attachments')
        .listAll();
    for (final file in own.items) {
      await file.delete();
    }
  } catch (e) {
    debugPrint('Could not delete the user\'s own files: $e');
  }
}

final accountDeletionProvider = Provider<AccountDeletion>((ref) =>
    AccountDeletion(
      trips: ref.watch(tripRepositoryProvider),
      removeFiles: _removeStoredFiles,
      removeOwnData: _removeOwnData,
      removeTravelDocuments:
          ref.watch(travelDocumentServerProvider).removeAccount,
      tidyTravelDocuments: ref.watch(travelDocumentServerProvider).tidy,
    ));
