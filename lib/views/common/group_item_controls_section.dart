import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'plan_editor.dart';

/// How a flight, stay or activity is shared in a group trip, in its editor.
/// Shows nothing for a trip without a group.
class GroupItemControlsSection extends ConsumerWidget {
  final GroupItemType itemType;

  /// Null for a new item
  final Object? item;
  final bool isVisibleToGroup;
  final ValueChanged<bool> onVisibilityChanged;

  /// Adds something of the user's own that goes with the group's item
  final VoidCallback? onQuickAdd;
  final String? quickAddLabel;

  const GroupItemControlsSection(
      {super.key,
      required this.itemType,
      required this.item,
      required this.isVisibleToGroup,
      required this.onVisibilityChanged,
      this.onQuickAdd,
      this.quickAddLabel});

  String get _kind => itemType.displayName.toLowerCase();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    final group = ref.watch(activeGroupProvider).value;
    if (trip == null ||
        !trip.isInGroup ||
        group == null ||
        PlanReceiver.of(context) != null) {
      return const SizedBox.shrink();
    }
    final canEdit = ref.watch(canEditActiveTripProvider);
    final owner = item == null ? null : ownerOf(item!);
    final Widget section;
    if (owner == null || !owner.isGroupItem) {
      section = _personal(context, ref, trip, canEdit);
    } else if (owner.isOf(trip.id,
        coordinates: ref.watch(coordinatesActiveGroupProvider))) {
      section = _own(context, ref, trip, group, owner, canEdit);
    } else {
      section = _others(context, ref, trip, owner, canEdit);
    }
    return KeyedSubtree(
        key: const ValueKey('group_item_controls_section'), child: section);
  }

  /// Runs [action] and closes the editor, whose item has changed.
  Future<void> _change(BuildContext context, Future<void> Function() action,
      {required String failed, required String done}) async {
    final navigator = Navigator.of(context);
    if (await attempt(context, action, failed: failed, done: done) &&
        context.mounted) {
      navigator.maybePop();
    }
  }

  Widget _personal(
      BuildContext context, WidgetRef ref, Trip trip, bool canEdit) {
    final coordinates = trip.isCoordinatedBy(ref.watch(currentUserIdProvider));
    return RowBlock(children: [
      SwitchEntry(
        key: const ValueKey('item_group_visibility_toggle'),
        title: 'Show it to the group',
        subtitle: isVisibleToGroup
            ? 'The others can see this $_kind'
            : 'Only ${trip.privateTo} can see this $_kind',
        value: isVisibleToGroup,
        onChanged: canEdit ? onVisibilityChanged : null,
      ),
      if (item != null && canEdit)
        RowEntry(
          key: const ValueKey('upgrade_to_group_button'),
          icon: Icons.groups_outlined,
          title: coordinates ? 'Add to other trips' : 'Share as a group $_kind',
          subtitle: coordinates
              ? 'Once for all of them, or as a copy for each'
              : 'It joins the plans of every party',
          onTap: () async {
            final navigator = Navigator.of(context);
            if (await sharePlan(context, ref, item!) && context.mounted) {
              navigator.pop();
            }
          },
        ),
    ]);
  }

  Widget _own(BuildContext context, WidgetRef ref, Trip trip, TripGroup group,
      PlanOwner owner, bool canEdit) {
    final repo = ref.read(tripRepositoryProvider);
    final coordinates =
        trip.isCoordinatedBy(ref.watch(currentUserIdProvider));
    final taking = [
      for (final p in group.sortedParties)
        if ((owner.participantTripIds?.contains(p.tripId) ?? true) &&
            !owner.excludedTripIds.contains(p.tripId))
          p,
    ];
    final others =
        group.sortedParties.where((p) => p.tripId != trip.id).toList();
    String name(GroupPartySummary p) =>
        p.tripId == trip.id && !coordinates ? 'You' : p.displayName;

    return TintPanel(
      icon: Icons.groups_outlined,
      title: 'Group $_kind',
      end: owner.ownedByCoordinators ? 'You coordinate it' : 'You own it',
      children: [
        RowEntry(
          key: const ValueKey('group_item_participants_chip'),
          icon: Icons.people_outline_rounded,
          title: 'Taking part',
          subtitle: taking.length == group.partyTrips.length
              ? 'Everyone in the group'
              : '${taking.length} of ${group.partyTrips.length} parties: '
                  '${taking.map(name).join(', ')}',
          onTap: !canEdit
              ? null
              : () async {
                  final choice = await _chooseParticipants(
                      context,
                      group,
                      owner.ownedByCoordinators ? null : trip.id,
                      owner.participantTripIds);
                  if (choice == null || !context.mounted) return;
                  await _change(
                    context,
                    () => ref
                        .read(planActionsProvider)
                        .setParticipants(item!, choice.ids),
                    failed: 'Who takes part could not be changed',
                    done: 'Who takes part was changed',
                  );
                },
        ),
        if (canEdit && !owner.ownedByCoordinators && others.isNotEmpty)
          RowEntry(
            key: const ValueKey('transfer_ownership_button'),
            icon: Icons.swap_horiz_rounded,
            title: 'Hand over to another party',
            subtitle: 'They can then change it, and you no longer can',
            onTap: () => showActions(
              context,
              title: 'Hand over to',
              [
                for (final p in others)
                  MenuAction(Icons.person_outline_rounded, p.displayName,
                      () async {
                    if (!await confirm(context,
                            title: 'Hand over to ${p.displayName}?',
                            text: 'Only they can then change this $_kind, or '
                                'hand it back.',
                            action: 'Hand over') ||
                        !context.mounted) {
                      return;
                    }
                    await _change(
                      context,
                      () => repo.transferGroupItemOwnership(
                        groupId: owner.groupId!,
                        itemType: itemType,
                        itemId: owner.id,
                        newOwnerTripId: p.tripId,
                        newOwnerPartyName: p.displayName,
                      ),
                      failed: 'It could not be handed over',
                      done: '${p.displayName} can change it now',
                    );
                  }),
              ],
            ),
          ),
        if (canEdit && !owner.ownedByCoordinators)
          RowEntry(
            key: const ValueKey('downgrade_from_group_button'),
            icon: Icons.undo_rounded,
            title: 'Make it only yours again',
            subtitle: 'The others stop seeing it in their plans',
            onTap: () async {
              if (!await confirm(context,
                      title: 'Make it only yours again?',
                      text: 'It disappears from the plans of the other '
                          'parties.',
                      action: 'Only mine') ||
                  !context.mounted) {
                return;
              }
              await _change(
                context,
                () => ref.read(planActionsProvider).takeBack(trip, item!),
                failed: 'It could not be changed',
                done: 'It is only yours again',
              );
            },
          ),
      ],
    );
  }

  Widget _others(BuildContext context, WidgetRef ref, Trip trip,
      PlanOwner owner, bool canEdit) {
    final taking = !owner.excludedTripIds.contains(trip.id) &&
        (owner.participantTripIds?.contains(trip.id) ?? true);
    return RowBlock(children: [
      SwitchEntry(
        key: const ValueKey('group_item_participation_toggle'),
        title: switch (itemType) {
          GroupItemType.stay => 'We\'re staying here',
          GroupItemType.flight => 'We\'re on this flight',
          GroupItemType.activity => 'We\'re taking part',
        },
        subtitle: switch (itemType) {
          GroupItemType.activity => 'Turn off if you do something else',
          _ => 'Turn off if you booked something else',
        },
        value: taking,
        onChanged: !canEdit
            ? null
            : (joins) => _change(
                  context,
                  () => ref
                      .read(tripRepositoryProvider)
                      .setGroupItemParticipation(
                        groupId: owner.groupId!,
                        itemType: itemType,
                        itemId: owner.id,
                        partyTripId: trip.id,
                        isParticipating: joins,
                      ),
                  failed: 'It could not be changed',
                  done: joins
                      ? 'It is in your plans'
                      : 'It is no longer in your plans',
                ),
      ),
      if (onQuickAdd != null && quickAddLabel != null && canEdit)
        RowEntry(
          key: ValueKey('group_quick_add_linked_${itemType.name}'),
          icon: Icons.add_rounded,
          title: quickAddLabel!,
          onTap: onQuickAdd,
        ),
    ]);
  }

  /// Null if the user does not change anything. Ids are null for everyone.
  Future<({List<String>? ids})?> _chooseParticipants(BuildContext context,
      TripGroup group, String? ownId, List<String>? current) {
    final parties = group.sortedParties;
    final chosen = {...current ?? parties.map((p) => p.tripId), ?ownId};
    return showEditor<({List<String>? ids})>(
      context,
      (context) => StatefulBuilder(builder: (context, setState) {
        final everyone = parties.every((p) => chosen.contains(p.tripId));
        return SheetFrame(
          title: 'Who takes part?',
          footer: FilledButton(
            key: const ValueKey('save_participants'),
            onPressed: chosen.isEmpty
                ? null
                : () => Navigator.pop(
                    context, (ids: everyone ? null : chosen.toList())),
            child: const Text('Done'),
          ),
          children: [
            RowBlock(children: [
              SwitchEntry(
                title: 'Everyone',
                subtitle: 'Also parties that join later',
                value: everyone,
                onChanged: (on) => setState(() {
                  chosen.clear();
                  if (ownId != null) chosen.add(ownId);
                  if (on) chosen.addAll(parties.map((p) => p.tripId));
                }),
              ),
              for (final p in parties)
                SwitchEntry(
                  title: p.tripId == ownId ? '${p.displayName} (you)' : p.displayName,
                  value: chosen.contains(p.tripId),
                  onChanged: p.tripId == ownId
                      ? null
                      : (on) => setState(() => on
                          ? chosen.add(p.tripId)
                          : chosen.remove(p.tripId)),
                ),
            ]),
          ],
        );
      }),
    );
  }
}
