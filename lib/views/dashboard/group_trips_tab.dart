import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import 'group_trip_detail_screen.dart';
import 'group_trip_dialogs.dart';

/// Lists every active group the user belongs to, linked trip or not.
class GroupTripsTab extends ConsumerWidget {
  const GroupTripsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(userGroupTripsProvider);
    // Prefer the last known list over a transient error or reload.
    final groups = groupsAsync.value;
    if (groups == null) {
      if (!groupsAsync.hasError) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load your group trips.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(allUserGroupsProvider),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final actions = Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        ElevatedButton.icon(
          key: const ValueKey('group_tab_create_button'),
          onPressed: () => GroupTripDetailScreen.createAndOpen(context),
          icon: const Icon(Icons.add),
          label: const Text('Create Group Trip'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('group_tab_join_button'),
          onPressed: () => JoinGroupTripDialog.show(context),
          icon: const Icon(Icons.key_rounded),
          label: const Text('Join Group Trip'),
        ),
      ],
    );

    if (groups.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            key: const ValueKey('group_trips_empty_state'),
            children: [
              const Icon(
                Icons.groups_outlined,
                size: 64,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 16),
              const Text(
                'No group trips yet',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'A group trip brings separate trips together, so friends can share plans while each party keeps its own itinerary.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              actions,
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final group in groups) _GroupTripCard(group: group),
        const SizedBox(height: 4),
        actions,
      ],
    );
  }
}

class _GroupTripCard extends ConsumerWidget {
  final TripGroup group;

  const _GroupTripCard({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    final linkedTrips = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => group.partyTrips.containsKey(t.id))
        .map((t) => t.title)
        .toList();
    final partyCount = group.partyTrips.length;

    return Card(
      key: ValueKey('group_card_${group.id}'),
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: () => GroupTripDetailScreen.open(context, group.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (group.isOwnedBy(userId)) ...[
                    const SizedBox(width: 8),
                    const GroupOwnerBadge(),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                group.destination,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              Text(
                '${DateFormatters.formatTripDateRange(group.startDate, group.endDate)} • $partyCount ${partyCount == 1 ? 'party' : 'parties'}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    linkedTrips.isEmpty
                        ? Icons.link_off_rounded
                        : Icons.link_rounded,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      linkedTrips.isEmpty
                          ? 'No trip linked'
                          : linkedTrips.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
              GroupInviteCodeRow(group: group),
            ],
          ),
        ),
      ),
    );
  }
}

class GroupOwnerBadge extends StatelessWidget {
  const GroupOwnerBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'Owner',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: Color(0xFF92400E),
        ),
      ),
    );
  }
}
