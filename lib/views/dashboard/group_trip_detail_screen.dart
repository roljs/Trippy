import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import 'group_trip_dialogs.dart';
import 'group_trips_tab.dart';

class GroupTripDetailScreen extends ConsumerWidget {
  final String groupId;

  const GroupTripDetailScreen({super.key, required this.groupId});

  static Future<void> open(BuildContext context, String groupId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupTripDetailScreen(groupId: groupId),
      ),
    );
  }

  /// Shows the create dialog, then opens the new group.
  static Future<void> createAndOpen(BuildContext context) async {
    final created = await CreateGroupTripDialog.show(context);
    if (created != null && context.mounted) await open(context, created.id);
  }

  void _openTrip(BuildContext context, WidgetRef ref, Trip trip) {
    ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
    ref.read(navTabIndexProvider.notifier).setTab(0);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _delete(BuildContext context, TripGroup group) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (await DeleteGroupDialog.show(context, group) != true) return;
    if (navigator.mounted) navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text('Group "${group.title}" was deleted.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    final groupsAsync = ref.watch(userGroupTripsProvider);
    final group = groupsAsync.value
        ?.where((g) => g.id == groupId)
        .firstOrNull;
    if (group == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Group Trip')),
        body: Center(
          child: groupsAsync.value == null && !groupsAsync.hasError
              ? const CircularProgressIndicator()
              : const Text('You are no longer part of this group.'),
        ),
      );
    }

    final isOwner = group.isOwnedBy(userId);
    final myTrips = {
      for (final t in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (group.partyTrips.containsKey(t.id)) t.id: t,
    };
    final canLink = isOwner ||
        myTrips.values.any((t) => t.getRole(userId)?.canEdit ?? false);

    return Scaffold(
      appBar: AppBar(title: Text(group.title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        group.destination,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isOwner) const GroupOwnerBadge(),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormatters.formatTripDateRange(
                    group.startDate,
                    group.endDate,
                  ),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                GroupInviteCodeRow(group: group),
                const Divider(height: 24),
                Text(
                  'Parties (${group.partyTrips.length})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (group.partyTrips.isEmpty)
                  const Text(
                    'No trips are linked yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                for (final party in group.sortedParties)
                  _PartyTile(
                    group: group,
                    party: party,
                    myTrip: myTrips[party.tripId],
                    userId: userId,
                    onOpen: (trip) => _openTrip(context, ref, trip),
                  ),
                if (canLink) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      key: const ValueKey('link_trip_button'),
                      onPressed: () => LinkTripDialog.show(context, group),
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Link a trip'),
                    ),
                  ),
                ],
                if (isOwner) ...[
                  const Divider(height: 32),
                  const Text(
                    'Manage group',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('edit_group_button'),
                        onPressed: () =>
                            EditGroupDetailsDialog.show(context, group),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit details'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('transfer_group_button'),
                        onPressed: () =>
                            TransferGroupOwnershipDialog.show(context, group),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('Transfer ownership'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('delete_group_button'),
                        onPressed: () => _delete(context, group),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Delete group'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PartyTile extends ConsumerWidget {
  final TripGroup group;
  final GroupPartySummary party;

  /// The party's trip when the user is on it, otherwise null.
  final Trip? myTrip;
  final String userId;
  final ValueChanged<Trip> onOpen;

  const _PartyTile({
    required this.group,
    required this.party,
    required this.myTrip,
    required this.userId,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = myTrip;
    final trip = mine ?? ref.watch(peerTripProvider(party.tripId)).value;

    return Card(
      key: ValueKey('group_party_${party.tripId}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: parsePartyColor(party.colorHex),
                  child: Text(
                    party.initials,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mine == null
                            ? party.displayName
                            : '${party.displayName} (You)',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (trip != null)
                        Text(
                          '${trip.title} • ${DateFormatters.formatTripDateRange(trip.startDate, trip.endDate)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (mine != null)
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    key: ValueKey('open_trip_${mine.id}'),
                    onPressed: () => onOpen(mine),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open trip'),
                  ),
                  if (mine.getRole(userId)?.canEdit ?? false)
                    TextButton.icon(
                      key: ValueKey('unlink_trip_${mine.id}'),
                      onPressed: () =>
                          UnlinkTripDialog.show(context, group, mine),
                      icon: const Icon(Icons.link_off_rounded, size: 16),
                      label: const Text('Unlink my trip'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
