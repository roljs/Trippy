import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';

class ParticipantLensBar extends ConsumerWidget {
  const ParticipantLensBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTrip = ref.watch(activeTripProvider);
    if (activeTrip == null || !activeTrip.isInGroup) {
      return const SizedBox.shrink();
    }
    final group = ref.watch(activeGroupProvider).value;
    if (group == null || group.partyTrips.isEmpty) {
      return const SizedBox.shrink();
    }

    final lens = ref.watch(participantLensProvider);
    final selectedIds = ref.watch(effectiveLensTripIdsProvider);
    final notifier = ref.read(participantLensProvider.notifier);

    // Ensure own party appears first
    final parties = List<GroupPartySummary>.from(group.sortedParties);
    parties.sort((a, b) {
      if (a.tripId == activeTrip.id) return -1;
      if (b.tripId == activeTrip.id) return 1;
      return a.joinedAt.compareTo(b.joinedAt);
    });
    final allPartyIds = parties.map((p) => p.tripId).toList();

    GroupPartySummary? peekedParty;
    if (lens.isPeek && selectedIds.length == 1) {
      peekedParty = group.partyForTrip(selectedIds.first);
    }

    return Column(
      key: const ValueKey('participant_lens_bar'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(
              bottom: BorderSide(color: AppColors.border.withValues(alpha: 0.7)),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final party in parties) ...[
                  _PartyLensPill(
                    key: ValueKey('lens_pill_${party.tripId}'),
                    label: party.tripId == activeTrip.id
                        ? 'You'
                        : party.displayName,
                    color: parsePartyColor(party.colorHex),
                    isSelected: selectedIds.contains(party.tripId),
                    showCheckbox: lens.isCombine,
                    onTap: () {
                      if (lens.isCombine) {
                        notifier.toggleCombineParty(
                          party.tripId,
                          ownTripId: activeTrip.id,
                          allPartyTripIds: allPartyIds,
                        );
                      } else if (party.tripId == activeTrip.id) {
                        notifier.selectSolo();
                      } else {
                        notifier.peekParty(party.tripId, ownTripId: activeTrip.id);
                      }
                    },
                    onLongPress: () {
                      notifier.toggleCombineParty(
                        party.tripId,
                        ownTripId: activeTrip.id,
                        allPartyTripIds: allPartyIds,
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                if (parties.length > 1) ...[
                  const SizedBox(width: 2),
                  _ActionLensChip(
                    key: const ValueKey('lens_combine_toggle'),
                    icon: lens.isCombine
                        ? Icons.layers_rounded
                        : Icons.layers_outlined,
                    label: 'Combine',
                    isActive: lens.isCombine && !lens.isAllSelected,
                    onTap: () {
                      if (lens.isCombine) {
                        notifier.selectSolo();
                      } else {
                        notifier.enterCombineMode(activeTrip.id);
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  _ActionLensChip(
                    key: const ValueKey('lens_all_chip'),
                    icon: Icons.groups_rounded,
                    label: 'All',
                    isActive: lens.isAllSelected,
                    onTap: () {
                      if (lens.isAllSelected) {
                        notifier.selectSolo();
                      } else {
                        notifier.selectAll(allPartyIds);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        if (lens.isPeek && peekedParty != null)
          Container(
            key: const ValueKey('lens_peek_banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            color: parsePartyColor(peekedParty.colorHex).withValues(alpha: 0.14),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: parsePartyColor(peekedParty.colorHex),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "Viewing ${peekedParty.displayName}'s plan • Read-only",
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: parsePartyColor(peekedParty.colorHex),
                    ),
                  ),
                ),
                InkWell(
                  key: const ValueKey('lens_back_to_mine_btn'),
                  onTap: () => notifier.selectSolo(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Back to mine',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: parsePartyColor(peekedParty.colorHex),
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (lens.isCombine)
          Container(
            key: const ValueKey('lens_combine_banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            color: AppColors.primaryContainer.withValues(alpha: 0.45),
            child: Row(
              children: [
                const Icon(Icons.layers_rounded, size: 14, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    lens.isAllSelected
                        ? 'Combined view • All ${parties.length} parties'
                        : 'Combined view • ${selectedIds.length} parties selected',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                InkWell(
                  key: const ValueKey('lens_back_to_mine_btn'),
                  onTap: () => notifier.selectSolo(),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Solo view',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PartyLensPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSelected;
  final bool showCheckbox;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _PartyLensPill({
    super.key,
    required this.label,
    required this.color,
    required this.isSelected,
    required this.showCheckbox,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? color.withValues(alpha: 0.16) : Colors.grey.shade100,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? color : AppColors.border,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCheckbox)
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 13,
                  color: isSelected ? color : AppColors.textMuted,
                )
              else
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isSelected ? color : color.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? color : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionLensChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _ActionLensChip({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isActive ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: isActive ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isActive ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable compact pill badge showing a participant or Group badge on cards.
class PartyAttributionBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isGroupItem;
  final bool compact;

  const PartyAttributionBadge({
    super.key,
    required this.label,
    required this.color,
    this.isGroupItem = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = isGroupItem ? AppColors.primary : color;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 1.5 : 2.5,
      ),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isGroupItem) ...[
            Icon(Icons.groups_rounded, size: compact ? 10 : 12, color: badgeColor),
            const SizedBox(width: 3),
          ] else ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            isGroupItem ? (compact ? 'GRP' : 'Group • $label') : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              fontWeight: FontWeight.w700,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }
}
