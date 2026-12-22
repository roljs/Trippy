import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'display_providers.dart';

/// The small tasks of learning by hand
enum TourTask { booking, dinner, flight, invite, group }

/// Whether the sample trip replaces the user's own ones on the screen.
class GuidedTourNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;
  void end() => state = false;
}

final guidedTourProvider =
    NotifierProvider<GuidedTourNotifier, bool>(GuidedTourNotifier.new);

/// Whether this part of the app shows the sample trip, which has no account
final isSampleProvider = Provider<bool>((ref) => false);

/// The tasks that were done once, on this device
class TourTasksNotifier extends DeviceChoiceNotifier<Set<TourTask>> {
  @override
  String get storageKey => 'trippy_tour_tasks';
  @override
  Set<TourTask> get initial => const {};
  @override
  Set<TourTask> decode(String stored) =>
      {for (final name in stored.split(',')) ?TourTask.values.asNameMap()[name]};
  @override
  String? encode(Set<TourTask> value) =>
      value.isEmpty ? null : value.map((task) => task.name).join(',');
}

final tourTasksProvider = NotifierProvider<TourTasksNotifier, Set<TourTask>>(
    TourTasksNotifier.new);

/// Places a task leads to that leave no trace in the trips
enum TourPlace { wallet, document, invite }

class TourPlacesNotifier extends Notifier<Set<TourPlace>> {
  @override
  Set<TourPlace> build() => const {};

  void reached(TourPlace place) {
    if (!state.contains(place)) state = {...state, place};
  }

  void clear() => state = const {};
}

final tourPlacesProvider =
    NotifierProvider<TourPlacesNotifier, Set<TourPlace>>(
        TourPlacesNotifier.new);

/// Called by the screens that tasks lead to when they open.
void reachedInTour(WidgetRef ref, TourPlace place) {
  // Providers cannot change while widgets are being built
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (ref.context.mounted) {
      ref.read(tourPlacesProvider.notifier).reached(place);
    }
  });
}
