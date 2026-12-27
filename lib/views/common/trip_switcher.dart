import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../dashboard/trip_editor.dart';
import '../ui/ui.dart';

/// Trips by when they are, as seen on [now].
typedef TripsByTime = ({
  List<Trip> current,
  List<Trip> upcoming,
  List<Trip> past,
});

/// The soonest upcoming and the most recent past trip come first.
TripsByTime tripsByTime(List<Trip> trips, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final current = <Trip>[], upcoming = <Trip>[], past = <Trip>[];
  for (final trip in trips) {
    final start = DateUtils.dateOnly(trip.startDate);
    final end = DateUtils.dateOnly(trip.endDate);
    (today.isBefore(start)
            ? upcoming
            : today.isAfter(end)
                ? past
                : current)
        .add(trip);
  }
  current.sort((a, b) => a.startDate.compareTo(b.startDate));
  upcoming.sort((a, b) => a.startDate.compareTo(b.startDate));
  past.sort((a, b) => b.endDate.compareTo(a.endDate));
  return (current: current, upcoming: upcoming, past: past);
}

/// The menu below the name of the trip. [context] is that of the name.
Future<void> showTripSwitcher(BuildContext context, WidgetRef ref) async {
  final now = ref.read(currentTimeProvider);
  final active = ref.read(activeTripProvider);
  final userId = ref.read(currentUserIdProvider);
  final all = ref.read(userTripsProvider).value ?? const <Trip>[];
  final trips =
      tripsByTime([...all.where((t) => !t.isCoordinatedBy(userId))], now);
  // Those that are over stay under All trips
  final planned = tripsByTime(
      [...all.where((t) => t.isCoordinatedBy(userId))], now);
  final coordinated = [
    ...planned.current,
    ...planned.upcoming,
    if (planned.past.any((t) => t.id == active?.id)) active!,
  ];
  final width = min(420.0, MediaQuery.sizeOf(context).width - 16);

  PopupMenuItem<VoidCallback> heading(String text) => PopupMenuItem(
        enabled: false,
        height: 36,
        child: Text(text,
            style: TideText.bodyStrong
                .copyWith(color: context.tide.inkMuted)),
      );
  PopupMenuItem<VoidCallback> entry(Trip trip) => PopupMenuItem(
        key: ValueKey('switch_to_${trip.id}'),
        value: () =>
            ref.read(activeTripIdProvider.notifier).selectTrip(trip.id),
        child: Semantics(
          selected: trip.id == active?.id,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(TideRadius.small),
                child: SizedBox(
                    width: 56,
                    height: 44,
                    child: TripPicture.of(trip, small: true)),
              ),
              const SizedBox(width: TideSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.titleFor(userId),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TideText.bodyStrong),
                    Text(
                        DateFormatters.tripDates(trip.startDate, trip.endDate,
                            now: now),
                        style: TideText.detail
                            .copyWith(color: context.tide.inkMuted)),
                  ],
                ),
              ),
              if (trip.id == active?.id)
                Icon(Icons.check_rounded, color: context.tide.primary),
            ]),
          ),
        ),
      );
  PopupMenuItem<VoidCallback> action(
          IconData icon, String label, VoidCallback run) =>
      PopupMenuItem(
        value: run,
        child: Row(children: [
          Icon(icon, size: 22),
          const SizedBox(width: TideSpace.s3),
          Text(label, style: TideText.body),
        ]),
      );

  final activeIsPast = trips.past.any((t) => t.id == active?.id);
  final chosen = await showMenu<VoidCallback>(
    context: context,
    position: menuPosition(context),
    constraints: BoxConstraints(minWidth: width, maxWidth: width),
    items: [
      if (activeIsPast) ...[heading('Past'), entry(active!)],
      if (trips.current.isNotEmpty) heading('Now'),
      ...trips.current.map(entry),
      if (trips.upcoming.isNotEmpty) heading('Upcoming'),
      ...trips.upcoming.map(entry),
      if (coordinated.isNotEmpty) heading('Trips you coordinate'),
      ...coordinated.map(entry),
      const PopupMenuDivider(),
      action(Icons.luggage_outlined, 'All trips',
          ref.read(navigationProvider.notifier).openTrips),
      action(Icons.add_rounded, 'New trip', () {
        if (context.mounted) openTripEditor(context);
      }),
    ],
  );
  chosen?.call();
}
