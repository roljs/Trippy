import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/group_logistics.dart';
import '../../state/travel_wallet_providers.dart';
import '../ui/ui.dart';
import 'logistics_screen.dart';

/// How many travelers of a coordinated trip joined or were invited
class InvitationBadge extends ConsumerWidget {
  final Trip trip;
  const InvitationBadge(this.trip, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = trip.travelers.length;
    if (all == 0) {
      return const StatusBadge('Lets you manage it', icon: Icons.check_rounded);
    }
    final joined = trip.travelers.where((t) => trip.hasJoined(t.id)).length;
    if (joined > 0) {
      return StatusBadge(joined == all ? 'Joined' : '$joined of $all joined',
          icon: Icons.check_rounded, tone: BadgeTone.ok);
    }
    final invites = ref.watch(openInvitesProvider(trip.id)).value ?? const {};
    final now = ref.watch(currentTimeProvider);
    final invited = trip.travelers
        .where((t) =>
            trip.statusOf(t.id, invites[t.id], now) == TravelerStatus.invited)
        .length;
    return invited > 0
        ? StatusBadge(all == 1 ? 'Invited' : '$invited of $all invited',
            icon: Icons.schedule_rounded)
        : const StatusBadge('Not invited', tone: BadgeTone.brand);
  }
}

/// What a trip still needs, as a number
class ToDoBadge extends ConsumerWidget {
  final String groupId;
  final String tripId;
  const ToDoBadge({super.key, required this.groupId, required this.tripId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final party = ref
        .watch(groupLogisticsProvider(groupId))
        .where((p) => p.tripId == tripId)
        .firstOrNull;
    if (party == null || !party.isKnown) return const SizedBox.shrink();
    final gaps = ref.watch(groupGapsProvider(groupId))[tripId] ?? const [];
    return gaps.isEmpty
        ? const StatusBadge('Nothing missing',
            icon: Icons.check_rounded, tone: BadgeTone.ok)
        : StatusBadge('${gaps.length} to do', tone: BadgeTone.warn);
  }
}

/// Opens Logistics and says how many trips need something
class LogisticsRow extends ConsumerWidget {
  final String groupId;
  const LogisticsRow({super.key, required this.groupId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known =
        ref.watch(groupLogisticsProvider(groupId)).where((p) => p.isKnown);
    final gaps = ref.watch(groupGapsProvider(groupId));
    final open = gaps.values.where((g) => g.isNotEmpty).length;
    return RowEntry(
      key: const ValueKey('logistics_button'),
      icon: Icons.view_list_outlined,
      title: 'Logistics',
      subtitle: known.isEmpty
          ? 'Travel, stays and days of everybody'
          : open == 0
              ? 'Nothing is missing'
              : '$open of ${gaps.length} trips '
                  '${open == 1 ? 'needs' : 'need'} something',
      onTap: () => LogisticsScreen.open(context, groupId),
    );
  }
}
