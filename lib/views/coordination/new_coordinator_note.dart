import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';

/// Tells a traveler once that somebody new can see and change their trip.
class NewCoordinatorNote extends ConsumerWidget {
  const NewCoordinatorNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final added = ref.watch(newCoordinatorsProvider);
    final group = ref.watch(activeGroupProvider).value;
    final trip = ref.watch(activeTripProvider);
    if (added.isEmpty || group == null || trip == null) {
      return const SizedBox.shrink();
    }
    final names = joinNames([for (final id in added) group.coordinatorName(id)]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: NoteBanner(
        key: const ValueKey('new_coordinator_note'),
        icon: Icons.visibility_outlined,
        title: '$names can now see and change this trip',
        text: 'As ${added.length == 1 ? 'co-manager' : 'co-managers'} of '
            '${group.title}, private plans and documents too.',
        action: TextButton(
          key: const ValueKey('new_coordinator_ok'),
          onPressed: () => ref
              .read(knownCoordinatorsProvider.notifier)
              .know(trip.id, trip.coordinatorIds),
          child: const Text('OK'),
        ),
      ),
    );
  }
}
