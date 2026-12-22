import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/trip_providers.dart';
import '../dashboard/trip_editor.dart';
import '../dashboard/trip_transfer.dart';
import '../ui/ui.dart';
import 'assistant_flow.dart';
import 'assistant_coach.dart';
import 'guided_tour.dart';

/// What Day, Itinerary and Plans show while there is no trip: where to start.
class NoTripView extends ConsumerWidget {
  const NoTripView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(userTripsProvider);
    if (trips.isLoading && !trips.hasValue) return const LoadingCards();
    if (trips.value?.isNotEmpty ?? false) {
      return EmptyState(
        icon: Icons.luggage_outlined,
        title: 'No trip selected',
        text: 'Pick a trip to see its plans.',
        actions: [
          FilledButton(
            key: const ValueKey('no_trip_start'),
            onPressed: ref.read(navigationProvider.notifier).openTrips,
            child: const Text('Open my trips'),
          ),
        ],
      );
    }
    return PageList(maxWidth: 520, children: [
      const AssistantResumeCard(),
      SurfaceBlock(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(
                height: 150, child: TripPicture(scene: TripScene.road)),
            Padding(
              padding: const EdgeInsets.all(TideSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Where to first?', style: TideText.title),
                  const SizedBox(height: TideSpace.s1),
                  Text('Create a trip, or join one with a link or code.',
                      style: TideText.body
                          .copyWith(color: context.tide.inkMuted)),
                  const SizedBox(height: TideSpace.s4),
                  ButtonRow(children: [
                    FilledButton.icon(
                      key: const ValueKey('no_trip_start'),
                      onPressed: () => openTripEditor(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('New trip'),
                    ),
                    OutlinedButton(
                      key: const ValueKey('no_trip_join'),
                      onPressed: () => JoinTripSheet.show(context),
                      child: const Text('Join a trip'),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
      RowBlock(children: [
        RowEntry(
          key: const ValueKey('no_trip_assistant'),
          icon: Icons.smart_toy_outlined,
          title: 'Let your assistant plan',
          subtitle: 'Connect Claude, ChatGPT or Gemini',
          onTap: () => AssistantFlow.open(context),
        ),
        RowEntry(
          key: const ValueKey('no_trip_tour'),
          icon: Icons.explore_outlined,
          title: 'Show me around',
          subtitle: 'A short look at what Trippy does',
          onTap: () => GuidedTour.start(context, ref),
        ),
      ]),
    ]);
  }
}
