import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../common/plan_editor.dart';
import '../ui/ui.dart';

/// Says whose trip is being changed to whoever plans it for them, above [note].
class WhoseTrip extends ConsumerWidget {
  final Widget? note;
  const WhoseTrip({super.key, this.note});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null ||
        !trip.isCoordinatedBy(ref.watch(currentUserIdProvider))) {
      return note ?? const SizedBox.shrink();
    }
    final several = PlanReceiver.of(context) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (several)
            const Icon(Icons.groups_outlined, size: 20)
          else
            PersonMark(trip.travelerNames,
                color: parsePartyColor(trip.groupPartyColor), size: 22),
          const SizedBox(width: TideSpace.s2),
          Flexible(
            child: Text(
                several
                    ? 'Next, choose who takes part'
                    : 'In the trip of ${trip.travelerNames}',
                key: const ValueKey('whose_trip'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TideText.label),
          ),
        ]),
        if (note != null) ...[const SizedBox(height: 4), note!],
      ],
    );
  }
}
