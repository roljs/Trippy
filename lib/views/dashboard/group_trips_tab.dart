import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'group_trip_detail_screen.dart';
import 'group_trip_dialogs.dart';
import 'trip_transfer.dart';

/// Lists every active group the user belongs to, linked trip or not.
class GroupTripsTab extends ConsumerWidget {
  const GroupTripsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(userGroupTripsProvider);
    // Prefer the last known list over a transient error or reload.
    final groups = state.value;
    if (groups == null) {
      return state.hasError
          ? EmptyState.failed(
              what: 'Your group trips',
              onRetry: () => ref.invalidate(allUserGroupsProvider))
          : const LoadingCards();
    }
    if (groups.isEmpty) {
      return EmptyState(
        key: const ValueKey('group_trips_empty_state'),
        icon: Icons.groups_outlined,
        title: 'Travel with other parties',
        text: 'Everyone keeps their own trip. You choose what to share and see '
            'it all together.',
        actions: [
          FilledButton.icon(
            key: const ValueKey('group_tab_create_button'),
            onPressed: () => GroupTripDetailScreen.createAndOpen(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New group trip'),
          ),
          TextButton(
            key: const ValueKey('group_tab_join_button'),
            onPressed: () => JoinTripSheet.show(context),
            child: const Text('Join with a code'),
          ),
        ],
      );
    }
    return PageList(clearOfButton: true, columns: true, children: [
      for (final group in groups) _GroupCard(group: group),
    ]);
  }
}

class _GroupCard extends ConsumerWidget {
  final TripGroup group;
  const _GroupCard({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = TideText.detail.copyWith(color: context.tide.inkMuted);
    final userId = ref.watch(currentUserIdProvider);
    final trips = [
      for (final trip in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (group.partyTrips.containsKey(trip.id) &&
            !trip.isCoordinatedBy(userId))
          trip,
    ];
    final managed = group.isCoordinator(userId) &&
        (group.mode == GroupMode.coordinated || group.hasCoordinatedTrips);
    final count = group.partyTrips.length;
    final owner = group.isOwnedBy(userId);
    return SurfaceBlock(
      key: ValueKey('group_card_${group.id}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      onTap: () => GroupTripDetailScreen.open(context, group.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(TideRadius.small),
              child: SizedBox(
                width: 76,
                height: 64,
                child: TripPicture(
                    scene: TripScene.forDestination(group.destination),
                    small: true),
              ),
            ),
            const SizedBox(width: TideSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TideText.subhead),
                  Text(
                      '${DateFormatters.tripDates(group.startDate, group.endDate, now: ref.watch(currentTimeProvider))}'
                      ' · $count ${count == 1 ? 'party' : 'parties'}',
                      style: muted),
                  Text(
                      trips.isEmpty
                          ? managed
                              ? 'You plan the trips'
                              : 'No trip linked'
                          : 'Your trip: ${trips.map((t) => t.title).join(', ')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted),
                ],
              ),
            ),
          ]),
          const SizedBox(height: TideSpace.s1),
          Wrap(
            spacing: TideSpace.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (trips.isEmpty && owner && !managed)
                TideChip('Link a trip',
                    key: ValueKey('link_trip_${group.id}'),
                    icon: Icons.link_rounded,
                    onTap: () => LinkTripDialog.show(context, group)),
              // In a coordinated group, travelers are invited one by one
              if (group.mode == GroupMode.self) ...[
                TideChip.copy(context, group.inviteCode,
                    key: ValueKey('copy_group_code_${group.id}')),
                TideChip('Invite',
                    key: ValueKey('share_group_code_${group.id}'),
                    icon: Icons.ios_share_rounded,
                    onTap: () => shareGroupInvite(context, group)),
              ],
              if (managed && !owner)
                const StatusBadge('Co-manager', tone: BadgeTone.brand),
              if (owner)
                const StatusBadge('Owner', tone: BadgeTone.brand),
            ],
          ),
        ],
      ),
    );
  }
}
