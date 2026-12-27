import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../coordination/co_managers_screen.dart';
import '../coordination/invite_travelers.dart';
import '../coordination/logistics_screen.dart';
import '../coordination/people_sheet.dart';
import '../coordination/traveler_badges.dart';
import '../coordination/travelers_step.dart';
import '../photos/photo_hub_screen.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'group_trip_dialogs.dart';

/// A group: its code, its parties, and what its members and owner can do.
class GroupTripDetailScreen extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<GroupTripDetailScreen> createState() =>
      _GroupTripDetailScreenState();
}

class _GroupTripDetailScreenState extends ConsumerState<GroupTripDetailScreen> {
  String get groupId => widget.groupId;

  @override
  void initState() {
    super.initState();
    // Reaches trips that a co-manager was not added to yet, as after losing
    // the connection
    final me = ref.read(currentUserIdProvider);
    ref
        .read(tripRepositoryProvider)
        .syncCoordinators(groupId, me)
        .catchError((Object e) => debugPrint('Could not reach all trips: $e'));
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
  Widget build(BuildContext context) {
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
    final coordinates = group.isCoordinator(userId);
    final managed = coordinates &&
        (group.mode == GroupMode.coordinated || group.hasCoordinatedTrips);
    final mine = [
      for (final trip in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (group.partyTrips.containsKey(trip.id) &&
            !trip.isCoordinatedBy(userId))
          trip,
    ];
    final planned = coordinatedTrips(
        group, ref.watch(userTripsProvider).value ?? const [], userId);
    bool canEdit(Trip trip) => trip.getRole(userId)?.canEdit ?? false;
    final editable = mine.where(canEdit).toList();
    final unlinkable = editable
        .where((t) => t.can(userId, TripAction.takeOutOfGroup))
        .toList();
    final parties = group.sortedParties;
    final trip = mine.firstOrNull;

    return PageFrame(
      title: group.title,
      subtitle: '${group.destination} · '
          '${DateFormatters.tripDates(group.startDate, group.endDate)}',
      body: PageList(children: [
        if (managed)
          RowBlock(children: [
            if (parties.isNotEmpty) LogisticsRow(groupId: group.id),
            RowEntry(
              key: const ValueKey('co_managers_button'),
              icon: Icons.manage_accounts_outlined,
              title: 'Co-managers',
              subtitle: _helpers(group, userId),
              onTap: () => CoManagersScreen.open(context, group.id),
            ),
          ]),
        if (trip == null && isOwner && !managed)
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
        if (group.mode == GroupMode.self)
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
        GroupTitle(
          managed ? 'Travelers' : 'Parties',
          action: coordinates
              ? TextButton.icon(
                  key: const ValueKey('add_travelers_button'),
                  onPressed: () => TravelersStep.show(context, group),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(managed ? 'Add' : 'Plan for others'),
                )
              : null,
        ),
        if (parties.isEmpty)
          Text(managed ? 'Nobody is traveling yet.' : 'No trips are linked yet.',
              style: TideText.body.copyWith(color: context.tide.inkMuted))
        else
          RowBlock(children: [
            for (final party in parties)
              if (planned.where((t) => t.id == party.tripId).firstOrNull
                  case final trip?)
                _TravelerRow(
                    group: group,
                    trip: trip,
                    onOpen: () => _openTrip(context, ref, trip))
              else
                _party(context, ref, group, party,
                    mine.where((t) => t.id == party.tripId).firstOrNull,
                    canEdit),
          ]),
        if (planned
            .any((t) => t.travelers.any((who) => !t.hasJoined(who.id))))
          ButtonRow(children: [
            OutlinedButton.icon(
              key: const ValueKey('invite_travelers_button'),
              onPressed: () => InviteTravelersSheet.show(context, group.id),
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Invite travelers'),
            ),
          ]),
        for (final trip in mine)
          if (!coordinates && (trip.ownerId == userId || trip.isCoordinated)) ...[
            GroupTitle(mine.length == 1 ? 'Your trip' : trip.title),
            if (trip.ownerId == userId)
              CoordinationSwitch(
                key: ValueKey('coordination_${trip.id}'),
                coordinators: group.coordinatorNames,
                value: trip.isCoordinated,
                onChanged: (on) => _allow(trip, on, group),
              )
            else
              RowBlock(children: [
                RowEntry(
                  key: ValueKey('coordinated_${trip.id}'),
                  icon: Icons.visibility_outlined,
                  title: 'On this trip',
                  subtitle:
                      '${joinNames(group.coordinatorNames)} can see and '
                      'change everything on it',
                  onTap: () => TripPeopleSheet.show(context, trip),
                ),
              ]),
          ],
        if (editable.isNotEmpty || (managed && mine.isEmpty))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('link_trip_button'),
              onPressed: () => LinkTripDialog.show(context, group),
              icon: const Icon(Icons.link_rounded),
              label: Text(
                  mine.isEmpty ? 'Link your own trip' : 'Link another trip'),
            ),
          ),
        for (final trip in editable) ...[
          GroupTitle(editable.length == 1
              ? 'Plans you add from now on'
              : 'New plans of ${trip.title}'),
          PlansPrivacy(
            value: trip.groupDefaultVisibility,
            text: 'You can change this for each plan.',
            coordinated: trip.isCoordinated,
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
        if (coordinates || unlinkable.isNotEmpty) ...[
          const GroupTitle('Manage'),
          RowBlock(children: [
            if (coordinates && group.mode == GroupMode.coordinated)
              RowEntry(
                key: ValueKey('share_group_code_${group.id}'),
                icon: Icons.key_rounded,
                title: 'Invite with the group\'s code',
                subtitle: 'For people who bring a trip of their own',
                onTap: () => shareGroupInvite(context, group),
              ),
            if (coordinates && !managed && parties.isNotEmpty)
              RowEntry(
                key: const ValueKey('logistics_button'),
                icon: Icons.view_list_outlined,
                title: 'Logistics',
                subtitle: 'Travel, stays and days of everybody',
                onTap: () => LogisticsScreen.open(context, group.id),
              ),
            if (coordinates && !managed)
              RowEntry(
                key: const ValueKey('co_managers_button'),
                icon: Icons.manage_accounts_outlined,
                title: 'Co-managers',
                subtitle: _helpers(group, userId),
                onTap: () => CoManagersScreen.open(context, group.id),
              ),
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
            for (final trip in unlinkable)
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

  String _helpers(TripGroup group, String me) {
    final names = [
      for (final id in group.coordinatorUserIds)
        if (id != me) group.coordinatorName(id),
    ];
    if (names.isEmpty) return 'Nobody helps you yet';
    return '${joinNames(names)} ${names.length == 1 ? 'plans' : 'plan'} with '
        'you';
  }

  Future<void> _allow(Trip trip, bool on, TripGroup group) async {
    if (!on &&
        !await confirm(
          context,
          title: 'Manage your trip on your own?',
          text: '${joinNames(group.coordinatorNames)} can no longer see or '
              'change it. Plans they added stay.',
          action: 'End it',
        )) {
      return;
    }
    if (!mounted) return;
    final repo = ref.read(tripRepositoryProvider);
    await attempt(
        context,
        () => on
            ? repo.allowCoordination(trip.id)
            : repo.endCoordination(trip.id),
        failed: 'This couldn\'t be changed');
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

/// A trip the user coordinates: who joined, and what can be done for them
class _TravelerRow extends ConsumerWidget {
  final TripGroup group;
  final Trip trip;
  final VoidCallback onOpen;
  const _TravelerRow(
      {required this.group, required this.trip, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final name = trip.travelerNames;
    final waiting = [
      for (final t in trip.travelers)
        if (!trip.hasJoined(t.id)) t,
    ];
    return InkWell(
      key: ValueKey('group_party_${trip.id}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(children: [
          PersonMark(name, color: parsePartyColor(trip.groupPartyColor)),
          const SizedBox(width: TideSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TideText.subhead),
                Text(DateFormatters.tripDates(trip.startDate, trip.endDate),
                    style: TideText.detail
                        .copyWith(color: context.tide.inkMuted)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  InvitationBadge(trip),
                  ToDoBadge(groupId: group.id, tripId: trip.id),
                ]),
              ],
            ),
          ),
          ActionsButton(
            key: ValueKey('party_menu_${trip.id}'),
            tooltip: 'More for $name',
            title: name,
            actions: [
              MenuAction(Icons.open_in_new_rounded, 'Open trip', onOpen,
                  key: ValueKey('open_trip_${trip.id}')),
              for (final t in waiting)
                MenuAction(Icons.ios_share_rounded, 'Invite ${t.name}',
                    () => InviteTravelerSheet.show(context, trip, t),
                    key: ValueKey('invite_traveler_${t.id}')),
              if (trip.travelers.isNotEmpty)
                MenuAction(Icons.edit_outlined, 'Name, color and email',
                    () => EditTravelersSheet.show(context, group, trip),
                    key: ValueKey('edit_travelers_${trip.id}')),
              MenuAction(Icons.people_outline_rounded, 'On this trip',
                  () => TripPeopleSheet.show(context, trip),
                  key: ValueKey('people_${trip.id}')),
              if (trip.can(me, TripAction.makeTravelerOwner))
                for (final t in trip.travelers)
                  for (final id in trip.userIdsOf(t.id).take(1))
                    MenuAction(
                        Icons.swap_horiz_rounded,
                        'Make ${t.name} the owner',
                        () => makeOwner(context, ref, group, trip, t, id),
                        key: ValueKey('make_owner_${t.id}')),
              if (trip.can(me, TripAction.takeOutOfGroup))
                MenuAction(Icons.link_off_rounded, 'Take out of the group',
                    () => UnlinkTripDialog.show(context, group, trip),
                    key: ValueKey('unlink_trip_${trip.id}'),
                    destructive: true),
            ],
          ),
        ]),
      ),
    );
  }
}
