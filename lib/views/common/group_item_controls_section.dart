import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';

/// Pay-as-you-go Group Trip controls embedded in Activity, Stay, and Flight sheets.
/// Renders nothing for solo/couple trips not linked to a Group Trip.
class GroupItemControlsSection extends ConsumerWidget {
  final GroupItemType itemType;
  final bool isEditingExisting;
  final bool isGroupItem;
  final String? groupId;
  final String? ownerTripId;
  final String? ownerPartyName;
  final List<String>? participantTripIds;
  final List<String> excludedTripIds;
  final bool isVisibleToGroup;
  final ValueChanged<bool> onVisibilityChanged;
  final Future<void> Function(List<String>? participantTripIds)? onUpgradeToGroup;
  final Future<void> Function()? onDowngradeFromGroup;
  final Future<void> Function(GroupPartySummary newOwner)? onTransferOwnership;
  final Future<void> Function(List<String>? participantTripIds)?
      onUpdateParticipants;
  final Future<void> Function(bool isParticipating)? onToggleParticipation;
  final VoidCallback? onQuickAddLinkedPersonalActivity;
  final String? quickAddLinkedLabel;

  const GroupItemControlsSection({
    super.key,
    required this.itemType,
    required this.isEditingExisting,
    required this.isGroupItem,
    this.groupId,
    this.ownerTripId,
    this.ownerPartyName,
    this.participantTripIds,
    this.excludedTripIds = const [],
    required this.isVisibleToGroup,
    required this.onVisibilityChanged,
    this.onUpgradeToGroup,
    this.onDowngradeFromGroup,
    this.onTransferOwnership,
    this.onUpdateParticipants,
    this.onToggleParticipation,
    this.onQuickAddLinkedPersonalActivity,
    this.quickAddLinkedLabel,
  });

  Future<List<String>?> _pickParticipantsDialog(
    BuildContext context,
    TripGroup group,
    String ownTripId,
    List<String>? currentSelection,
  ) async {
    final allParties = group.sortedParties;
    bool selectAll = currentSelection == null;
    final selected = currentSelection != null
        ? Set<String>.from(currentSelection)
        : allParties.map((p) => p.tripId).toSet();

    final result = await showDialog<({bool all, Set<String> ids})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Participants for Group ${itemType.displayName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  value: selectAll,
                  title: const Text('All Group Participants'),
                  onChanged: (v) {
                    setLocal(() {
                      selectAll = v ?? true;
                      if (selectAll) {
                        selected
                          ..clear()
                          ..addAll(allParties.map((p) => p.tripId));
                      }
                    });
                  },
                ),
                const Divider(),
                for (final p in allParties)
                  CheckboxListTile(
                    value: selectAll || selected.contains(p.tripId),
                    title: Text(
                      p.tripId == ownTripId
                          ? '${p.displayName} (You)'
                          : p.displayName,
                    ),
                    onChanged: p.tripId == ownTripId
                        ? null
                        : (v) {
                            setLocal(() {
                              selectAll = false;
                              if (v == true) {
                                selected.add(p.tripId);
                              } else {
                                selected.remove(p.tripId);
                              }
                            });
                          },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(ctx, (all: selectAll, ids: selected)),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return null;
    return result.all ? null : result.ids.toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTrip = ref.watch(activeTripProvider);
    final group = ref.watch(activeGroupProvider).value;
    final canEditTrip = ref.watch(canEditActiveTripProvider);

    if (activeTrip == null || !activeTrip.isInGroup || group == null) {
      return const SizedBox.shrink();
    }

    final isOwnedByMyParty = !isGroupItem || ownerTripId == activeTrip.id;
    final totalParties = group.partyTrips.length;
    final activePartiesCount = participantTripIds == null
        ? (totalParties - excludedTripIds.length).clamp(0, totalParties)
        : participantTripIds!
            .where((id) => !excludedTripIds.contains(id))
            .length;
    final amParticipating = !excludedTripIds.contains(activeTrip.id) &&
        (participantTripIds == null ||
            participantTripIds!.contains(activeTrip.id));
    final otherParties =
        group.sortedParties.where((p) => p.tripId != activeTrip.id).toList();

    return Container(
      key: const ValueKey('group_item_controls_section'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isGroupItem
            ? AppColors.primaryContainer.withValues(alpha: 0.35)
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isGroupItem
              ? AppColors.primary.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isGroupItem) ...[
            Row(
              children: [
                const Icon(Icons.groups_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                const Text(
                  'Group Visibility',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                ChoiceChip(
                  key: const ValueKey('item_group_visibility_toggle'),
                  avatar: Icon(
                    isVisibleToGroup ? Icons.visibility_outlined : Icons.lock_outline,
                    size: 14,
                    color: isVisibleToGroup ? AppColors.primary : AppColors.textSecondary,
                  ),
                  label: Text(
                    isVisibleToGroup ? 'Visible to Group' : 'Private',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  selected: isVisibleToGroup,
                  onSelected: canEditTrip ? onVisibilityChanged : null,
                ),
              ],
            ),
            if (isEditingExisting && canEditTrip && onUpgradeToGroup != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('upgrade_to_group_button'),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                  label: Text('Upgrade to Group ${itemType.displayName}'),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Upgrade to Group ${itemType.displayName}?'),
                        content: Text(
                          'This ${itemType.displayName.toLowerCase()} will appear in all group participants\' views and sync live updates. Your party remains the sole owner. Linked activities stay personal.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Upgrade'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await onUpgradeToGroup!(null);
                    }
                  },
                ),
              ),
            ],
          ] else if (isOwnedByMyParty) ...[
            Row(
              children: [
                const Icon(Icons.groups_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Group ${itemType.displayName} • Owned by ${ownerPartyName ?? activeTrip.groupPartyName ?? 'Your Party'}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (onUpdateParticipants != null && canEditTrip)
                  ActionChip(
                    key: const ValueKey('group_item_participants_chip'),
                    avatar: const Icon(Icons.people_outline, size: 15),
                    label: Text(
                      '$activePartiesCount of $totalParties parties',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () async {
                      final updated = await _pickParticipantsDialog(
                        context,
                        group,
                        activeTrip.id,
                        participantTripIds,
                      );
                      // Only invoke when user didn't dismiss cancel
                      if (context.mounted) {
                        await onUpdateParticipants!(updated);
                      }
                    },
                  ),
                if (onTransferOwnership != null &&
                    canEditTrip &&
                    otherParties.isNotEmpty)
                  PopupMenuButton<GroupPartySummary>(
                    key: const ValueKey('transfer_ownership_button'),
                    onSelected: (party) async {
                      await onTransferOwnership!(party);
                    },
                    itemBuilder: (_) => otherParties
                        .map((p) => PopupMenuItem(
                              value: p,
                              child: Text('Transfer to ${p.displayName}'),
                            ))
                        .toList(),
                    child: Chip(
                      avatar: const Icon(Icons.swap_horiz_rounded, size: 15),
                      label: const Text(
                        'Transfer Ownership',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                if (onDowngradeFromGroup != null && canEditTrip)
                  ActionChip(
                    key: const ValueKey('downgrade_from_group_button'),
                    avatar: const Icon(Icons.arrow_downward_rounded, size: 15),
                    label: const Text(
                      'Downgrade to My Trip',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () async {
                      await onDowngradeFromGroup!();
                    },
                  ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                const Icon(Icons.groups_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Group ${itemType.displayName} • Owner: ${ownerPartyName ?? 'Peer'} (Read-only)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (onToggleParticipation != null && canEditTrip)
                  ChoiceChip(
                    key: const ValueKey('group_item_participation_toggle'),
                    avatar: Icon(
                      amParticipating
                          ? Icons.check_circle_outline
                          : Icons.remove_circle_outline,
                      size: 15,
                    ),
                    label: Text(
                      amParticipating ? 'Joining (Tap to Opt Out)' : 'Opted Out (Tap to Join)',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    selected: amParticipating,
                    onSelected: (val) => onToggleParticipation!(val),
                  ),
                if (onQuickAddLinkedPersonalActivity != null &&
                    quickAddLinkedLabel != null &&
                    canEditTrip)
                  ActionChip(
                    key: ValueKey('group_quick_add_linked_${itemType.name}'),
                    avatar: const Icon(Icons.add_circle_outline, size: 15),
                    label: Text(
                      quickAddLinkedLabel!,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: onQuickAddLinkedPersonalActivity,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
