import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/item_tabs.dart';
import '../common/modification_source_badge.dart';
import '../common/open_editors.dart';
import '../onboarding/assistant_flow.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

IconData stayIcon(StayType type) => switch (type) {
      StayType.hotel => Icons.bed_outlined,
      StayType.rental => Icons.holiday_village_outlined,
      StayType.overnightFlight => Icons.flight_rounded,
      StayType.nightTrain => Icons.train_outlined,
    };

/// Where the user sleeps, by check-in
class StaysView extends ConsumerWidget {
  /// Opens the editor if null
  final VoidCallback? onAddStay;
  final ValueChanged<Stay>? onStayTap;

  const StaysView({super.key, this.onAddStay, this.onStayTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeTripStaysProvider);
    final stays = [...ref.watch(lensScopedStaysProvider)]
      ..sort((a, b) => a.item.checkInDate.compareTo(b.item.checkInDate));
    if (!state.hasValue && stays.isEmpty) {
      return state.hasError
          ? EmptyState.failed(
              what: 'Your stays',
              onRetry: () => ref.invalidate(activeTripStaysProvider))
          : const LoadingCards();
    }
    if (stays.isEmpty) {
      final canAdd = ref.watch(canEditActiveTripProvider) &&
          !ref.watch(participantLensProvider).isPeek;
      return EmptyState(
        icon: Icons.bed_outlined,
        title: 'No stays yet',
        text: canAdd
            ? 'Add a hotel or rental and it shows on every night you sleep '
                'there.'
            : 'They show up here once somebody adds them.',
        actions: [
          if (canAdd) ...[
            FilledButton.icon(
              onPressed: onAddStay ?? () => openStayEditor(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add stay'),
            ),
            TextButton.icon(
              onPressed: () => AssistantFlow.open(context),
              icon: const Icon(Icons.smart_toy_outlined),
              label: const Text('Let my AI do it'),
            ),
          ],
        ],
      );
    }
    return PageList(columns: true, clearOfButton: true, children: [
      for (final scoped in stays)
        StayCard(
          scoped: scoped,
          onOpen: () => onStayTap == null
              ? openStayEditor(context, stay: scoped.item)
              : onStayTap!(scoped.item),
        ),
    ]);
  }
}

class StayCard extends ConsumerWidget {
  final ScopedItem<Stay> scoped;
  final VoidCallback onOpen;

  const StayCard({super.key, required this.scoped, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stay = scoped.item;
    final canEdit = scoped.isEditable;
    final linked = [
      for (final a in ref.watch(activeTripActivitiesProvider).value ??
          const <Activity>[])
        if (a.stayId == stay.id || stay.linkedActivityIds.contains(a.id)) a,
    ];
    final today = DateUtils.dateOnly(ref.watch(currentTimeProvider));
    final tonight = !today.isBefore(DateUtils.dateOnly(stay.checkInDate)) &&
        today.isBefore(DateUtils.dateOnly(stay.checkOutDate));
    final address = stay.address?.trim() ?? '';
    final inAir = stay.type == StayType.overnightFlight;
    final flight = stay.overnightFlight;
    final timeIn = stay.checkInTime ?? '', timeOut = stay.checkOutTime ?? '';

    return PlanCard(
      key: ValueKey('stay_${stay.id}'),
      kind: inAir ? PlanKind.flight : PlanKind.stay,
      icon: stayIcon(stay.type),
      title: stay.name,
      subtitle: inAir && flight != null
          ? '${flight.departureAirport} to ${flight.arrivalAirport}'
          : address.isEmpty
              ? stay.type.displayName
              : address,
      onTap: onOpen,
      badges: [
        if (tonight)
          const StatusBadge('Tonight',
              icon: Icons.nightlight_outlined, tone: BadgeTone.ok),
        ...partyBadge(scoped, 'stay_party_badge_${stay.id}'),
        if (stay.type != StayType.hotel)
          StatusBadge(stay.type.displayName),
        if (stay.isModifiedByMcp)
          ModificationSourceBadge(
              lastModifiedAt: stay.lastModifiedAt,
              lastModifiedSource: stay.lastModifiedSource),
      ],
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RouteRow(
          from: DateFormatters.dayHeader.format(stay.checkInDate),
          fromDetail: inAir
              ? 'Departs'
              : 'Check in ${DateFormatters.formatTimeString(timeIn)}'.trim(),
          between: nightsText(stay.nights),
          to: DateFormatters.dayHeader.format(stay.checkOutDate),
          toDetail: inAir
              ? 'Arrives'
              : 'Check out ${DateFormatters.formatTimeString(timeOut)}'.trim(),
        ),
        if (notesOnCard(context, stay.notes) case final notes?) ...[
          const SizedBox(height: TideSpace.s3),
          notes,
        ],
      ]),
      chips: [
        if (address.isNotEmpty)
          TideChip('Directions',
              icon: Icons.directions_outlined,
              tooltip: 'Open $address in Maps',
              onTap: () => MapLauncherHelper.openAddress(address)),
        if (stay.confirmationCode case final code? when code.isNotEmpty)
          TideChip.copy(context, code),
        ...documentChips(context, stay.attachments, stay.links),
      ],
      linked: [
        for (final activity in linked)
          LinkedPlan(activity, owner: canEdit ? stay : null),
      ],
      menu: canEdit
          ? PlanMenu(
              key: ValueKey('stay_menu_${stay.id}'),
              item: stay,
              name: stay.name,
              kind: 'stay',
              onEdit: onOpen,
              onDocuments: () =>
                  openStayEditor(context, stay: stay, tab: ItemTab.docs),
              onShowInDay: () =>
                  showInDay(ref, stay.checkInDate, stay.checkInTime),
              more: [
                MenuAction(Icons.add_link_rounded, 'Link an activity',
                    () => linkPlanTo(context, ref, stay)),
              ],
              canShare: !stay.isGroupItem,
            )
          : null,
    );
  }
}
