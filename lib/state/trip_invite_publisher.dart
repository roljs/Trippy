import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import 'trip_providers.dart';

/// Keeps the invite of every trip the user owns up to date.
///
/// Covers trips made before invites existed, by import or by an assistant, and
/// changes to the role that invited people get.
final tripInvitePublisherProvider = Provider<void>((ref) {
  final repo = ref.watch(tripRepositoryProvider);
  final userId = ref.watch(currentUserIdProvider);
  final published = <String>{};

  Future<void> publish(Trip trip) async {
    try {
      await repo.publishTripInvite(trip);
    } catch (e) {
      debugPrint('Could not publish the invite of ${trip.id}: $e');
    }
  }

  ref.listen(userTripsProvider, fireImmediately: true, (_, trips) {
    for (final trip in trips.value ?? const <Trip>[]) {
      if (trip.ownerId != userId) continue;
      final version =
          '${trip.id}/${trip.inviteCode}/${trip.defaultInviteRole.name}';
      if (published.add(version)) unawaited(publish(trip));
    }
  });
});
