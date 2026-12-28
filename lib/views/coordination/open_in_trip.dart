import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_logistics.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../common/open_editors.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// Runs [open] with [tripId] as the open trip, on top of this screen, and then
/// goes back to the trip that was open. Asking there for a day leaves for it.
Future<void> inTrip(BuildContext context, String tripId,
    Future<void> Function() open) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final navigator = Navigator.of(context);
  final before = container.read(activeTripIdProvider);
  final navigation = container.read(navigationProvider.notifier);
  final visits = navigation.visits;
  container.read(activeTripIdProvider.notifier).selectTrip(tripId);
  await open();
  if (navigation.visits != visits) {
    if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
  } else {
    container.read(activeTripIdProvider.notifier).selectTrip(before);
  }
}

/// Opens a plan in the trip of [party], or for reading if the user is not on
/// that trip.
Future<void> openPlanOf(
    BuildContext context, PartyPlans party, Object item) async {
  if (!party.seesAll) {
    return showEditor(
        context, (_) => _SharedPlanSheet(party: party, item: item));
  }
  await inTrip(
    context,
    party.tripId,
    () => switch (item) {
      final Flight f => openFlightEditor(context, flight: f),
      final Stay s => openStayEditor(context, stay: s),
      final Activity a => openActivityEditor(context, activity: a),
      _ => throw ArgumentError.value(item),
    },
  );
}

/// Asks whose trip if there are several, and says how their plans differ.
Future<void> openEntry(BuildContext context, String title,
    List<({PartyPlans party, Object item})> of) async {
  final chosen = await chooseParty(context, title, of);
  if (chosen != null && context.mounted) {
    await openPlanOf(context, chosen.party, chosen.item);
  }
}

/// The only one, or the one the user picks. Null if they do not.
Future<({PartyPlans party, T item})?> chooseParty<T extends Object>(
    BuildContext context,
    String title,
    List<({PartyPlans party, T item})> of) async {
  if (of.length < 2) return of.firstOrNull;
  final details = _differences([for (final e in of) e.item]);
  return showEditor<({PartyPlans party, T item})>(
    context,
    (context) => SheetFrame(
      title: 'Whose trip?',
      children: [
        Text(title),
        RowBlock(children: [
          for (final (i, e) in of.indexed)
            RowEntry(
              key: ValueKey('whose_${e.party.tripId}'),
              leading: PersonMark(e.party.name,
                  color: parsePartyColor(e.party.colorHex)),
              title: e.party.name,
              titleTag: e.party.seesAll
                  ? null
                  : const StatusBadge('Shared plans only',
                      icon: Icons.visibility_outlined),
              subtitle: details[i],
              onTap: () => Navigator.pop(context, e),
            ),
        ]),
      ],
    ),
  );
}

/// For each of [items], only what is not the same for all
List<String> _differences(List<Object> items) {
  String dates(DateTime a, DateTime b) => DateFormatters.tripDates(a, b);
  Map<String, String?> facts(Object item) => switch (item) {
        final Flight f => {
            'Seat': f.seat,
            'Code': f.bookingRef,
          },
        final Stay s => {
            '': dates(s.checkInDate, s.checkOutDate),
            'Code': s.confirmationCode,
          },
        final Activity a => {
            '': a.bookingStatus.displayName,
            ' ': a.primaryLocation,
            'Code': a.confirmationRef,
          },
        _ => const {},
      };
  final all = [for (final item in items) facts(item)];
  bool differs(String key) => all.map((f) => f[key]?.trim() ?? '').toSet().length > 1;
  return [
    for (final f in all)
      [
        for (final MapEntry(:key, :value) in f.entries)
          if (differs(key))
            if (value != null && value.trim().isNotEmpty)
              '$key ${value.trim()}'.trim()
            else if (key.trim().isNotEmpty)
              'No ${key.toLowerCase()}',
      ].join(' · '),
  ];
}

/// A plan somebody shares, whose trip the user does not see
class _SharedPlanSheet extends StatelessWidget {
  final PartyPlans party;
  final Object item;
  const _SharedPlanSheet({required this.party, required this.item});

  @override
  Widget build(BuildContext context) {
    String at(DateTime d) => '${DateFormatters.dayHeader.format(d)}, '
        '${DateFormatters.time12.format(d)}';
    final (title, facts) = switch (item) {
      final Flight f => (
          flightName(f),
          {
            f.departureAirport: at(f.departureTime),
            f.arrivalAirport: at(f.arrivalTime),
          }
        ),
      final Stay s => (
          s.name,
          {
            DateFormatters.tripDates(s.checkInDate, s.checkOutDate):
                nightsText(s.nights),
            ?s.address: 'Address',
          }
        ),
      final Activity a => (
          a.title,
          {
            '${DateFormatters.dayHeader.format(a.date)}, ${activityTime(a)}':
                a.bookingStatus.displayName,
            ?a.primaryLocation: 'Place',
          }
        ),
      _ => throw ArgumentError.value(item),
    };
    return SheetFrame(title: title, children: [
      NoteBanner(
        key: const ValueKey('shared_plan_note'),
        icon: Icons.visibility_outlined,
        title: '${party.name} shares this with the group',
        text: 'Only they can change it.',
      ),
      RowBlock(children: [
        for (final MapEntry(:key, :value) in facts.entries)
          RowEntry(title: key, subtitle: value),
      ]),
    ]);
  }
}
