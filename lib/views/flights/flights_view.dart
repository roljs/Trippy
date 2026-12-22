import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../common/item_tabs.dart';
import '../common/modification_source_badge.dart';
import '../common/open_editors.dart';
import '../onboarding/assistant_flow.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// The flights of the trip, by departure
class FlightsView extends ConsumerWidget {
  /// Opens the editor if null
  final VoidCallback? onAddFlight;
  final ValueChanged<Flight>? onFlightTap;

  const FlightsView({super.key, this.onAddFlight, this.onFlightTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeTripFlightsProvider);
    final flights = [...ref.watch(lensScopedFlightsProvider)]..sort(
        (a, b) => a.item.departureTime.compareTo(b.item.departureTime));
    if (!state.hasValue && flights.isEmpty) {
      return state.hasError
          ? EmptyState.failed(
              what: 'Your flights',
              onRetry: () => ref.invalidate(activeTripFlightsProvider))
          : const LoadingCards();
    }
    if (flights.isEmpty) {
      final canAdd = ref.watch(canEditActiveTripProvider) &&
          !ref.watch(participantLensProvider).isPeek;
      return EmptyState(
        icon: Icons.flight_rounded,
        title: 'No flights yet',
        text: canAdd
            ? 'Add a flight and it shows up on your timeline, with its '
                'documents at hand.'
            : 'They show up here once somebody adds them.',
        actions: [
          if (canAdd) ...[
            FilledButton.icon(
              onPressed: onAddFlight ?? () => openFlightEditor(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add flight'),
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
      for (final scoped in flights)
        FlightCard(
          scoped: scoped,
          onOpen: () => onFlightTap == null
              ? openFlightEditor(context, flight: scoped.item)
              : onFlightTap!(scoped.item),
        ),
    ]);
  }
}

/// The short name of an airport: its code, or the name if it has none
String airportCode(String airport) =>
    RegExp(r'\b([A-Z]{3})\b').firstMatch(airport)?.group(1) ?? airport;

class FlightCard extends ConsumerWidget {
  final ScopedItem<Flight> scoped;
  final VoidCallback onOpen;

  const FlightCard({super.key, required this.scoped, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flight = scoped.item;
    final name = flightName(flight);
    final canEdit = scoped.isEditable;
    final transfers = [
      for (final a in ref.watch(activeTripActivitiesProvider).value ??
          const <Activity>[])
        if (a.flightId == flight.id || flight.linkedActivityIds.contains(a.id))
          a,
    ];
    final facts = {
      'Terminal': flight.terminal,
      'Gate': flight.gate,
      'Seat': flight.seat,
    };
    final leaves = flight.departureTime, lands = flight.arrivalTime;
    final otherDay = !DateUtils.isSameDay(leaves, lands);

    return PlanCard(
      key: ValueKey('flight_${flight.id}'),
      kind: PlanKind.flight,
      title: name,
      subtitle: [
        if (flight.airline.isNotEmpty && !name.contains(flight.airline))
          flight.airline,
        DateFormatters.dayHeader.format(leaves),
      ].join(', '),
      onTap: onOpen,
      badges: [
        ...partyBadge(scoped, 'flight_party_badge_${flight.id}'),
        if (flight.spansAcrossDays)
          const StatusBadge('Overnight', icon: Icons.bedtime_outlined),
        if (flight.isModifiedByMcp)
          ModificationSourceBadge(
              lastModifiedAt: flight.lastModifiedAt,
              lastModifiedSource: flight.lastModifiedSource),
      ],
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RouteRow(
          from: airportCode(flight.departureAirport),
          fromDetail: DateFormatters.time12.format(leaves),
          between: durationText(flight.duration),
          to: airportCode(flight.arrivalAirport),
          toDetail: DateFormatters.time12.format(lands) +
              (otherDay
                  ? ' (${DateFormatters.weekdayShort.format(lands)})'
                  : ''),
        ),
        if (notesOnCard(context, flight.notes) case final notes?) ...[
          const SizedBox(height: TideSpace.s3),
          notes,
        ],
      ]),
      chips: [
        for (final MapEntry(key: label, :value) in facts.entries)
          if (value != null && value.isNotEmpty)
            TideChip('$label $value',
                key: ValueKey('flight_detail_badge_${label}_$value'),
                icon: Icons.copy_rounded,
                onTap: () =>
                    copyText(context, value, message: '$label $value copied')),
        if (flight.bookingRef case final code? when code.isNotEmpty)
          TideChip.copy(context, code,
              key: ValueKey('flight_detail_badge_Booking Ref_$code')),
        ...documentChips(context, flight.attachments, flight.links),
      ],
      linked: [
        for (final transfer in transfers)
          LinkedPlan(transfer, owner: canEdit ? flight : null),
      ],
      menu: canEdit
          ? PlanMenu(
              key: ValueKey('flight_menu_${flight.id}'),
              item: flight,
              name: name,
              kind: 'flight',
              onEdit: onOpen,
              onDocuments: () => openFlightEditor(context,
                  flight: flight, tab: ItemTab.docs),
              onShowInDay: () =>
                  showInDay(ref, leaves, DateFormatters.time24.format(leaves)),
              more: [
                MenuAction(Icons.add_link_rounded, 'Link a transfer',
                    () => linkPlanTo(context, ref, flight)),
                MenuAction(
                    Icons.map_outlined,
                    'Departure airport in Maps',
                    () =>
                        MapLauncherHelper.openAddress(flight.departureAirport)),
              ],
              canShare: !flight.isGroupItem,
            )
          : null,
    );
  }
}
