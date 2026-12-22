import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/trip_providers.dart';
import '../attractions/attractions_view.dart';
import '../common/trip_screen.dart';
import '../flights/flights_view.dart';
import '../stays/stays_view.dart';
import '../ui/ui.dart';

/// Everything that is booked or planned, by kind
class PlansView extends ConsumerWidget {
  const PlansView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(plansSectionProvider);
    return TripScreen(
      headline: switch (section) {
        PlansSection.flights => 'Your flights',
        PlansSection.stays => 'Your stays',
        PlansSection.activities => 'Your activities',
      },
      control: Segments<PlansSection>(
        items: const {
          PlansSection.flights: 'Flights',
          PlansSection.stays: 'Stays',
          PlansSection.activities: 'Activities',
        },
        selected: section,
        onChanged: ref.read(plansSectionProvider.notifier).open,
        onHeader: true,
      ),
      // All three stay, so that each keeps its place and its filters
      body: IndexedStack(
        index: section.index,
        sizing: StackFit.expand,
        children: const [FlightsView(), StaysView(), AttractionsView()],
      ),
    );
  }
}
