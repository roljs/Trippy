import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../state/trip_providers.dart';
import '../common/welcome_tour_dialog.dart';

/// What the planner shows while there is no trip: where to start.
class NoTripView extends ConsumerWidget {
  const NoTripView({super.key});

  /// The Trips tab, where trips are created, joined and picked.
  static const _tripsTab = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(userTripsProvider);
    if (trips.isLoading && !trips.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    final isNew = trips.value?.isEmpty ?? false;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.luggage_outlined,
                size: 56, color: AppColors.primary),
            const SizedBox(height: 14),
            Text(
              isNew ? 'Welcome to Trippy' : 'No trip selected',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              isNew
                  ? 'Create your first trip, or join one with an invite code.'
                  : 'Pick a trip to see its plan.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('no_trip_start'),
              onPressed: () =>
                  ref.read(navTabIndexProvider.notifier).setTab(_tripsTab),
              child: Text(isNew ? 'Create or join a trip' : 'Open my trips'),
            ),
            if (isNew) ...[
              const SizedBox(height: 8),
              TextButton(
                key: const ValueKey('no_trip_tour'),
                onPressed: () => WelcomeTourDialog.show(context, ref),
                child: const Text('Take the 1-minute tour'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
