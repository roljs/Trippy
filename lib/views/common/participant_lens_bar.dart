import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';

/// Whose plans of a group trip are shown. Nothing for trips without a group.
class ParticipantLensBar extends ConsumerWidget {
  const ParticipantLensBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null || !trip.isInGroup) return const SizedBox.shrink();
    final group = ref.watch(activeGroupProvider).value;
    if (group == null || group.partyTrips.isEmpty) {
      return const SizedBox.shrink();
    }

    final lens = ref.watch(participantLensProvider);
    final selected = ref.watch(effectiveLensTripIdsProvider);
    final notifier = ref.read(participantLensProvider.notifier);
    final me = ref.watch(currentUserIdProvider);
    final coordinates = trip.isCoordinatedBy(me);
    // A coordinator sees all of these trips, not only what they share
    final openable = {
      if (group.isCoordinator(me))
        for (final t in ref.watch(userTripsProvider).value ?? const <Trip>[])
          if (t.groupId == group.id && t.getRole(me) != null) t.id,
    };
    // The own party comes first
    final parties = List<GroupPartySummary>.from(group.sortedParties)
      ..sort((a, b) {
        // Except while planning for others: then every trip keeps its place
        if (!coordinates && a.tripId == trip.id) return -1;
        if (!coordinates && b.tripId == trip.id) return 1;
        return a.joinedAt.compareTo(b.joinedAt);
      });
    final all = parties.map((p) => p.tripId).toList();
    final peeked = lens.isPeek && selected.length == 1
        ? group.partyForTrip(selected.first)
        : null;
    void toggle(GroupPartySummary party) => notifier.toggleCombineParty(
        party.tripId,
        ownTripId: trip.id,
        allPartyTripIds: all);

    return Material(
      key: const ValueKey('participant_lens_bar'),
      color: context.tide.background,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
                border:
                    Border(bottom: BorderSide(color: context.tide.line))),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                for (final party in parties)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TideChip(
                      party.tripId == trip.id && !coordinates
                          ? 'You'
                          : party.displayName,
                      key: ValueKey('lens_pill_${party.tripId}'),
                      outlined: true,
                      selected: selected.contains(party.tripId),
                      icon: selected.contains(party.tripId)
                          ? Icons.check_rounded
                          : null,
                      leading: selected.contains(party.tripId)
                          ? null
                          : PersonMark(party.displayName,
                              color: parsePartyColor(party.colorHex),
                              size: 22),
                      onTap: () {
                        if (lens.isCombine) {
                          toggle(party);
                        } else if (party.tripId == trip.id) {
                          notifier.selectSolo();
                        } else if (openable.contains(party.tripId)) {
                          ref
                              .read(activeTripIdProvider.notifier)
                              .selectTrip(party.tripId);
                        } else {
                          notifier.peekParty(party.tripId,
                              ownTripId: trip.id);
                        }
                      },
                      onLongPress: coordinates ? null : () => toggle(party),
                    ),
                  ),
                if (parties.length > 1 && !coordinates) ...[
                  TideChip(
                    'Combine',
                    key: const ValueKey('lens_combine_toggle'),
                    icon: Icons.layers_outlined,
                    outlined: true,
                    selected: lens.isCombine && !lens.isAllSelected,
                    tooltip: 'Choose several parties',
                    onTap: () => lens.isCombine
                        ? notifier.selectSolo()
                        : notifier.enterCombineMode(trip.id),
                  ),
                  const SizedBox(width: 8),
                  TideChip(
                    'All',
                    key: const ValueKey('lens_all_chip'),
                    icon: Icons.groups_outlined,
                    outlined: true,
                    selected: lens.isAllSelected,
                    onTap: () => lens.isAllSelected
                        ? notifier.selectSolo()
                        : notifier.selectAll(all),
                  ),
                ],
              ]),
            ),
          ),
          if (peeked != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: NoteBanner(
                key: const ValueKey('lens_peek_banner'),
                leading: PersonMark(peeked.displayName,
                    color: parsePartyColor(peeked.colorHex)),
                title: '${peeked.displayName}\'s plans',
                text: 'Only what ${peeked.displayName} shares',
                action: TextButton(
                  key: const ValueKey('lens_back_to_mine_btn'),
                  onPressed: notifier.selectSolo,
                  child: Text(coordinates
                      ? 'Back to ${trip.travelerNames}'
                      : 'Back to mine'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Whose plan it is, on cards of others and of the group
class PartyAttributionBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isGroupItem;

  const PartyAttributionBadge({
    super.key,
    required this.label,
    required this.color,
    this.isGroupItem = false,
  });

  @override
  Widget build(BuildContext context) => isGroupItem
      ? StatusBadge('Group · $label',
          icon: Icons.groups_rounded, tone: BadgeTone.brand)
      : Row(mainAxisSize: MainAxisSize.min, children: [
          PersonMark(label, color: color, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TideText.caption
                    .copyWith(color: context.tide.inkMuted)),
          ),
        ]);
}
