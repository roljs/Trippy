import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/trip_providers.dart';
import '../attractions/attractions_view.dart';
import '../common/trip_screen.dart';
import '../documents/docs_view.dart';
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
        PlansSection.docs => 'Your travel documents',
      },
      control: Segments<PlansSection>(
        items: const {
          PlansSection.flights: 'Flights',
          PlansSection.stays: 'Stays',
          PlansSection.activities: 'Activities',
          PlansSection.docs: 'Docs',
        },
        selected: section,
        onChanged: ref.read(plansSectionProvider.notifier).open,
        onHeader: true,
      ),
      // All stay, so that each keeps its place and its filters
      body: IndexedStack(
        index: section.index,
        sizing: StackFit.expand,
        children: [
          const FlightsView(),
          const StaysView(),
          const AttractionsView(),
          // Not loaded for those who never look at it
          _OnceOpen(
              isOpen: section == PlansSection.docs, child: const DocsView()),
        ],
      ),
    );
  }
}

/// Builds [child] from the first time it is shown.
class _OnceOpen extends StatefulWidget {
  final bool isOpen;
  final Widget child;
  const _OnceOpen({required this.isOpen, required this.child});

  @override
  State<_OnceOpen> createState() => _OnceOpenState();
}

class _OnceOpenState extends State<_OnceOpen> {
  bool _wasOpen = false;

  @override
  Widget build(BuildContext context) =>
      (_wasOpen = _wasOpen || widget.isOpen)
          ? widget.child
          : const SizedBox.shrink();
}
