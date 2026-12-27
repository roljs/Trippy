import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../photos/photo_hub_screen.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'group_trip_dialogs.dart';

/// A group: its code, its parties, and what its members and owner can do.
class GroupTripDetailScreen extends ConsumerWidget {
  final String groupId;

  const GroupTripDetailScreen({super.key, required this.groupId});

  static Future<void> open(BuildContext context, String groupId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => GroupTripDetailScreen(groupId: groupId)));

  /// Shows the sheet for a new group, then opens the group.
  static Future<void> createAndOpen(BuildContext context) async {
    final created = await CreateGroupTripDialog.show(context);
    if (created != null && context.mounted) await open(context, created.id);
  }

  void _openTrip(BuildContext context, WidgetRef ref, Trip trip,
      {List<String>? together}) {
    ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
    if (together != null) {
      ref.read(participantLensProvider.notifier).selectAll(together);
    }
    ref.read(navigationProvider.notifier).openDay();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, TripGroup group) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await deleteGroup(context, ref, group)) return;
    if (navigator.mounted) navigator.pop();
    messenger.showSnackBar(
        SnackBar(content: Text('Group "${group.title}" was deleted.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    final state = ref.watch(userGroupTripsProvider);
    final group = state.value?.where((g) => g.id == groupId).firstOrNull;
    if (group == null) {
      return PageFrame(
        title: 'Group trip',
        body: state.value == null && !state.hasError
            ? const LoadingCards()
            : const EmptyState(
                icon: Icons.groups_outlined,
                title: 'You are no longer part of this group.',
                text: 'Your own trips are still here.',
              ),
      );
    }

    final isOwner = group.isOwnedBy(userId);
    final mine = [
      for (final trip in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (group.partyTrips.containsKey(trip.id)) trip,
    ];
    bool canEdit(Trip trip) => trip.getRole(userId)?.canEdit ?? false;
    final editable = mine.where(canEdit).toList();
    final parties = group.sortedParties;
    final trip = mine.firstOrNull;

    return PageFrame(
      title: group.title,
      subtitle: '${group.destination} · '
          '${DateFormatters.tripDates(group.startDate, group.endDate)}',
      body: PageList(children: [
        if (trip == null && isOwner)
          TintPanel(
            icon: Icons.link_rounded,
            title: 'Link your trip',
            children: [
              const Text('Then your plans and theirs show up together.'),
              ButtonRow(children: [
                if (ref.watch(linkableTripsProvider).isNotEmpty)
                  FilledButton(
                    key: const ValueKey('link_trip_button'),
                    onPressed: () => LinkTripDialog.show(context, group),
                    child: const Text('Choose a trip'),
                  ),
                OutlinedButton.icon(
                  key: const ValueKey('link_new_trip_button'),
                  onPressed: () =>
                      LinkTripDialog.show(context, group, createNew: true),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New trip'),
                ),
              ]),
            ],
          ),
        RowBlock(children: [GroupInviteCodeRow(group: group)]),
        if (trip != null)
          ButtonRow(children: [
            if (parties.length > 1)
              FilledButton.icon(
                key: const ValueKey('see_group_together'),
                onPressed: () => _openTrip(context, ref, trip,
                    together: [for (final p in parties) p.tripId]),
                icon: const Icon(Icons.groups_rounded),
                label: const Text('See together'),
              ),
            OutlinedButton.icon(
              key: const ValueKey('group_photos'),
              onPressed: () {
                ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
                PhotoHubScreen.open(context);
              },
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Photos'),
            ),
          ]),
        const GroupTitle('Parties'),
        if (parties.isEmpty)
          Text('No trips are linked yet.',
              style: TideText.body.copyWith(color: context.tide.inkMuted))
        else
          RowBlock(children: [
            for (final party in parties)
              _party(context, ref, group, party,
                  mine.where((t) => t.id == party.tripId).firstOrNull,
                  canEdit),
          ]),
        if (editable.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('link_trip_button'),
              onPressed: () => LinkTripDialog.show(context, group),
              icon: const Icon(Icons.link_rounded),
              label: const Text('Link another trip'),
            ),
          ),
        for (final trip in editable) ...[
          GroupTitle(editable.length == 1
              ? 'Plans you add from now on'
              : 'New plans of ${trip.title}'),
          PlansPrivacy(
            value: trip.groupDefaultVisibility,
            text: 'You can change this for each plan.',
            onChanged: (value) => attempt(
              context,
              () => ref.read(tripRepositoryProvider).updatePartyGroupSettings(
                    groupId: group.id,
                    tripId: trip.id,
                    displayName: trip.groupPartyName ??
                        group.partyForTrip(trip.id)?.displayName ??
                        'Me',
                    colorHex: trip.groupPartyColor ??
                        group.partyForTrip(trip.id)?.colorHex ??
                        kGroupPartyColorPalette.first,
                    defaultVisibility: value,
                  ),
              failed: 'This couldn\'t be changed',
            ),
          ),
        ],
        if (isOwner || editable.isNotEmpty) ...[
          const GroupTitle('Manage'),
          RowBlock(children: [
            if (isOwner) ...[
              RowEntry(
                key: const ValueKey('edit_group_button'),
                icon: Icons.edit_outlined,
                title: 'Edit details',
                onTap: () => EditGroupDetailsDialog.show(context, group),
              ),
              RowEntry(
                key: const ValueKey('replace_group_code'),
                icon: Icons.autorenew_rounded,
                title: 'Replace invite code',
                subtitle: 'The old one stops working',
                onTap: () => replaceGroupCode(context, ref, group),
              ),
              RowEntry(
                key: const ValueKey('transfer_group_button'),
                icon: Icons.swap_horiz_rounded,
                title: 'Hand over the group',
                onTap: () =>
                    TransferGroupOwnershipDialog.show(context, group),
              ),
            ],
            for (final trip in editable)
              RowEntry(
                key: ValueKey('unlink_trip_${trip.id}'),
                icon: Icons.link_off_rounded,
                title: editable.length == 1
                    ? 'Unlink my trip'
                    : 'Unlink ${trip.title}',
                onTap: () => UnlinkTripDialog.show(context, group, trip),
              ),
            if (isOwner)
              RowEntry(
                key: const ValueKey('delete_group_button'),
                icon: Icons.delete_outline_rounded,
                title: 'Delete group',
                destructive: true,
                end: const SizedBox.shrink(),
                onTap: () => _delete(context, ref, group),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _party(
      BuildContext context,
      WidgetRef ref,
      TripGroup group,
      GroupPartySummary party,
      Trip? mine,
      bool Function(Trip) canEdit) {
    final title = mine?.title ?? party.tripTitle;
    final start = mine?.startDate ?? party.tripStartDate;
    final end = mine?.endDate ?? party.tripEndDate;
    final dates = title == null || start == null || end == null
        ? null
        : '$title, ${DateFormatters.tripDates(start, end)}';
    return RowEntry(
      key: ValueKey('group_party_${party.tripId}'),
      leading: PersonMark(party.displayName,
          color: parsePartyColor(party.colorHex)),
      title: party.displayName,
      subtitle: mine == null ? dates : 'Your party · $dates',
      end: mine == null
          ? const SizedBox.shrink()
          : ActionsButton(
              key: ValueKey('party_menu_${party.tripId}'),
              tooltip: 'More for ${party.displayName}',
              title: party.displayName,
              actions: [
                MenuAction(Icons.open_in_new_rounded, 'Open trip',
                    () => _openTrip(context, ref, mine),
                    key: ValueKey('open_trip_${mine.id}')),
                if (canEdit(mine))
                  MenuAction(Icons.palette_outlined, 'Name and color',
                      () => PartyDialog.show(context, group, mine),
                      key: ValueKey('edit_party_${mine.id}')),
              ],
            ),
    );
  }
}
